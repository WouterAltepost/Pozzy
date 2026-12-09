"""l_locked_in: training plans, sessions and runs for Project Locked In (plan 0d)

Additive only: three new tables, so the code deployed before this keeps working once it
is applied.

Revision ID: l1000000lockedin
Revises: k1000000checkin
Create Date: 2026-12-09
"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision = 'l1000000lockedin'
down_revision = 'k1000000checkin'
branch_labels = None
depends_on = None

JSON = sa.JSON().with_variant(postgresql.JSONB(astext_type=sa.Text()), 'postgresql')


def _stamps():
    return (
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    )


def upgrade():
    op.create_table(
        'training_plans',
        sa.Column('id', sa.Uuid(), nullable=False),
        sa.Column('name', sa.String(length=100), nullable=False),
        sa.Column('start_date', sa.Date(), nullable=False),
        sa.Column('race_date', sa.Date(), nullable=False),
        sa.Column('race_name', sa.String(length=100), nullable=True),
        sa.Column('race_distance_m', sa.Integer(), nullable=False),
        sa.Column('goal_time_s', sa.Integer(), nullable=True),
        sa.Column('work_days', sa.Integer(), nullable=False),
        sa.Column('rest_days', sa.Integer(), nullable=False),
        sa.Column('habits', JSON, nullable=False),
        sa.Column('notes', sa.Text(), nullable=True),
        *_stamps(),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_table(
        'training_sessions',
        sa.Column('id', sa.Uuid(), nullable=False),
        sa.Column('plan_id', sa.Uuid(), nullable=False),
        sa.Column('tracker_id', sa.Uuid(), nullable=True),
        sa.Column('date', sa.Date(), nullable=False),
        sa.Column('planned_date', sa.Date(), nullable=False),
        sa.Column('week', sa.SmallInteger(), nullable=False),
        sa.Column('kind', sa.String(length=10), nullable=False),
        sa.Column('category', sa.String(length=10), nullable=False),
        sa.Column('title', sa.String(length=100), nullable=False),
        sa.Column('detail', sa.Text(), nullable=True),
        sa.Column('target_distance_m', sa.Integer(), nullable=True),
        sa.Column('position', sa.SmallInteger(), nullable=False),
        sa.Column('note', sa.Text(), nullable=True),
        *_stamps(),
        sa.ForeignKeyConstraint(['plan_id'], ['training_plans.id'], ondelete='CASCADE'),
        sa.ForeignKeyConstraint(['tracker_id'], ['trackers.id'], ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index('ix_training_sessions_plan_id', 'training_sessions', ['plan_id'])
    op.create_index('ix_training_sessions_tracker_id', 'training_sessions', ['tracker_id'])
    op.create_index('ix_training_sessions_date', 'training_sessions', ['date'])
    op.create_table(
        'runs',
        sa.Column('id', sa.Uuid(), nullable=False),
        sa.Column('date', sa.Date(), nullable=False),
        sa.Column('started_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('distance_m', sa.Integer(), nullable=False),
        sa.Column('duration_s', sa.Integer(), nullable=False),
        sa.Column('avg_hr', sa.SmallInteger(), nullable=True),
        sa.Column('effort', sa.SmallInteger(), nullable=True),
        sa.Column('knee_pain', sa.SmallInteger(), nullable=True),
        sa.Column('note', sa.Text(), nullable=True),
        sa.Column('source', sa.String(length=20), server_default='manual', nullable=False),
        sa.Column('external_id', sa.String(length=100), nullable=True),
        sa.Column('session_id', sa.Uuid(), nullable=True),
        *_stamps(),
        sa.ForeignKeyConstraint(['session_id'], ['training_sessions.id'], ondelete='SET NULL'),
        sa.PrimaryKeyConstraint('id'),
        sa.UniqueConstraint('external_id', name='uq_runs_external_id'),
    )
    op.create_index('ix_runs_date', 'runs', ['date'])
    op.create_index('ix_runs_session_id', 'runs', ['session_id'])
    if op.get_bind().dialect.name == 'postgresql':
        for table in ('training_plans', 'training_sessions', 'runs'):
            op.execute(f"ALTER TABLE {table} ENABLE ROW LEVEL SECURITY")


def downgrade():
    op.drop_index('ix_runs_session_id', table_name='runs')
    op.drop_index('ix_runs_date', table_name='runs')
    op.drop_table('runs')
    op.drop_index('ix_training_sessions_date', table_name='training_sessions')
    op.drop_index('ix_training_sessions_tracker_id', table_name='training_sessions')
    op.drop_index('ix_training_sessions_plan_id', table_name='training_sessions')
    op.drop_table('training_sessions')
    op.drop_table('training_plans')
