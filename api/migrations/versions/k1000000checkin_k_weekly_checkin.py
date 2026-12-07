"""k_weekly_checkin: weekly check-in fields, per habit answers, report state (plan 0c)

Additive only: new nullable columns, a boolean that defaults to false and one new
table, so the code deployed before this keeps working once it is applied.

Revision ID: k1000000checkin
Revises: j1000000habits
Create Date: 2026-12-07
"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision = 'k1000000checkin'
down_revision = 'j1000000habits'
branch_labels = None
depends_on = None

JSON = sa.JSON().with_variant(postgresql.JSONB(astext_type=sa.Text()), 'postgresql')

REVIEW_COLUMNS = (
    ('rating', sa.SmallInteger()),
    ('energy', sa.SmallInteger()),
    ('sleep', sa.SmallInteger()),
    ('stress', sa.SmallInteger()),
    ('mood', sa.SmallInteger()),
    ('tags', JSON),
    ('week_note', sa.Text()),
    ('weekend_note', sa.Text()),
    ('intent_kept', sa.String(length=10)),
    ('intent_next', sa.Text()),
    ('other_note', sa.Text()),
    ('checkin_submitted_at', sa.DateTime(timezone=True)),
    ('report_json', JSON),
    ('report_source', sa.String(length=20)),
    ('report_generated_at', sa.DateTime(timezone=True)),
    ('report_sent_at', sa.DateTime(timezone=True)),
    ('report_email_id', sa.String(length=100)),
)


def upgrade():
    # Only habits Wouter switches on get a card in the check-in.
    op.add_column('trackers', sa.Column('ask_in_review', sa.Boolean(), nullable=False, server_default=sa.false()))
    for name, type_ in REVIEW_COLUMNS:
        op.add_column('weekly_reviews', sa.Column(name, type_, nullable=True))
    op.create_table(
        'review_habit_answers',
        sa.Column('id', sa.Uuid(), nullable=False),
        sa.Column('week_start', sa.Date(), nullable=False),
        sa.Column('tracker_id', sa.Uuid(), nullable=False),
        sa.Column('flags', JSON, nullable=False),
        sa.Column('blockers', JSON, nullable=False),
        sa.Column('helpers', JSON, nullable=False),
        sa.Column('note', sa.Text(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.ForeignKeyConstraint(['tracker_id'], ['trackers.id'], ondelete='CASCADE'),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('week_start', 'tracker_id', name='uq_review_habit_answers_week_tracker'),
    )
    op.create_index('ix_review_habit_answers_tracker_id', 'review_habit_answers', ['tracker_id'])
    if op.get_bind().dialect.name == 'postgresql':
        op.execute("ALTER TABLE review_habit_answers ENABLE ROW LEVEL SECURITY")


def downgrade():
    op.drop_index('ix_review_habit_answers_tracker_id', table_name='review_habit_answers')
    op.drop_table('review_habit_answers')
    for name, _ in reversed(REVIEW_COLUMNS):
        op.drop_column('weekly_reviews', name)
    op.drop_column('trackers', 'ask_in_review')
