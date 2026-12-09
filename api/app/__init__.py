from pathlib import Path

from flask import Flask
from flask_cors import CORS

from .config import build_config, load_root_dotenv
from .errors import register_error_handlers
from .extensions import db, migrate
from .extensions import scheduler as scheduler_ext  # app.scheduler is also a submodule

API_ROOT = Path(__file__).resolve().parents[1]


def create_app(overrides: dict | None = None) -> Flask:
    """Application factory.

    `overrides` is used by tests: string values are treated like environment
    variables (so required-var validation sees them), every key is also applied
    to app.config afterwards so non-string test settings (e.g. SUPABASE_JWKS)
    can be injected.
    """
    overrides = overrides or {}
    load_root_dotenv()

    app = Flask(__name__)
    app.config.update(build_config(overrides))
    app.config.update(overrides)

    CORS(
        app,
        resources={r"/api/*": {"origins": [app.config["WEB_ORIGIN"]]}},
        allow_headers=["Authorization", "Content-Type"],
        methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    )

    db.init_app(app)
    migrate.init_app(app, db, directory=str(API_ROOT / "migrations"))
    scheduler_ext.configure(timezone=app.config["TZ"])

    from . import models  # noqa: F401  (registers all tables on the metadata)
    from .modules.ai.routes import bp as ai_bp
    from .modules.areas.routes import bp as areas_bp
    from .modules.captures.routes import bp as captures_bp
    from .modules.health.routes import bp as health_bp
    from .modules.me.routes import bp as me_bp
    from .modules.settings.routes import bp as settings_bp
    from .modules.dos.routes import bp as dos_bp
    from .modules.goals.routes import bp as goals_bp
    from .modules.hours.routes import bp as hours_bp
    from .modules.notes.routes import bp as notes_bp
    from .modules.reviews.routes import bp as reviews_bp
    from .modules.study.routes import bp as study_bp
    from .modules.trackers.routes import bp as trackers_bp
    from .modules.tasks.routes import bp as tasks_bp
    from .modules.calendar.routes import bp as calendar_bp
    from .modules.mail.routes import bp as mail_bp
    from .modules.push.routes import bp as push_bp
    from .modules.training.routes import bp as training_bp

    app.register_blueprint(health_bp)
    app.register_blueprint(me_bp)
    app.register_blueprint(settings_bp)
    app.register_blueprint(areas_bp)
    app.register_blueprint(tasks_bp)
    app.register_blueprint(dos_bp)
    app.register_blueprint(goals_bp)
    app.register_blueprint(trackers_bp)
    app.register_blueprint(hours_bp)
    app.register_blueprint(notes_bp)
    app.register_blueprint(study_bp)
    app.register_blueprint(calendar_bp)
    app.register_blueprint(mail_bp)
    app.register_blueprint(captures_bp)
    app.register_blueprint(ai_bp)
    app.register_blueprint(reviews_bp)
    app.register_blueprint(push_bp)
    app.register_blueprint(training_bp)

    register_error_handlers(app)

    from .scheduler import scheduler_enabled, start_scheduler

    if scheduler_enabled(app):
        start_scheduler(app)
    return app
