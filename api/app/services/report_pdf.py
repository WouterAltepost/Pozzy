"""Weekly report PDF (plan section 0c): a Jinja template rendered by WeasyPrint.

WeasyPrint loads Pango through ctypes when it is imported, so the import lives
inside html_to_pdf: without Pango one render fails, the app keeps running.
Railway gets Pango from api/railpack.json; on a Mac `brew install pango`.
Charts are inline SVG built here, so the PDF needs no plotting library.
"""
from pathlib import Path

from flask import render_template
from markupsafe import Markup

TEMPLATE_DIR = Path(__file__).resolve().parents[1] / "templates" / "reports"


class PdfUnavailable(RuntimeError):
    """WeasyPrint or the system libraries it needs (Pango) cannot be loaded."""


def html_to_pdf(html: str) -> bytes:
    try:
        from weasyprint import HTML
    except (ImportError, OSError) as exc:
        raise PdfUnavailable(f"WeasyPrint cannot load: {exc}") from exc
    # base_url makes url('fonts/...') in the templates resolve inside templates/reports.
    return HTML(string=html, base_url=str(TEMPLATE_DIR) + "/").write_pdf()


def render_pdf(template: str, **context) -> bytes:
    """Render templates/reports/<template> with context and return the PDF bytes."""
    return html_to_pdf(render_template(f"reports/{template}", **context))


def sparkline_svg(values: list[float | None], width: int = 120, height: int = 28, stroke: str = "#4F6BFF") -> Markup:
    """A small line chart for rates between 0 and 1. None is a gap; the last point gets a dot."""
    pad = 3
    n = len(values)
    if n == 0:
        return Markup(f'<svg width="{width}" height="{height}" viewBox="0 0 {width} {height}"></svg>')
    step = (width - 2 * pad) / max(n - 1, 1)

    def xy(i: int, v: float) -> tuple[float, float]:
        v = min(max(v, 0.0), 1.0)
        return round(pad + i * step, 1), round(height - pad - v * (height - 2 * pad), 1)

    segments, current = [], []
    for i, v in enumerate(values):
        if v is None:
            if current:
                segments.append(current)
            current = []
        else:
            current.append(xy(i, v))
    if current:
        segments.append(current)

    paths = []
    for seg in segments:
        d = "M" + " L".join(f"{x},{y}" for x, y in seg)
        paths.append(f'<path d="{d}" fill="none" stroke="{stroke}" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>')
    last = next(((i, v) for i, v in reversed(list(enumerate(values))) if v is not None), None)
    if last is not None:
        x, y = xy(*last)
        paths.append(f'<circle cx="{x}" cy="{y}" r="2.2" fill="{stroke}"/>')
    baseline = height - pad
    return Markup(
        f'<svg width="{width}" height="{height}" viewBox="0 0 {width} {height}" xmlns="http://www.w3.org/2000/svg">'
        f'<line x1="{pad}" y1="{baseline}" x2="{width - pad}" y2="{baseline}" stroke="#E3E5EC" stroke-width="1"/>'
        + "".join(paths)
        + "</svg>"
    )
