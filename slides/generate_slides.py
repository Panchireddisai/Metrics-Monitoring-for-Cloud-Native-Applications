"""
Generate 20-minute presentation slides for:
"Metrics Monitoring for Cloud-Native Applications"
Using python-pptx. Color palette: Ocean/Teal theme.
  Primary:   065A82 (deep blue)
  Secondary: 1C7293 (teal)
  Accent:    00B4D8 (sky)
  Light:     E8F4F8 (pale blue)
  White:     FFFFFF
  Dark:      1A1A2E (near-black)
"""

from pptx import Presentation
from pptx.util import Inches, Pt, Emu
from pptx.dml.color import RGBColor
from pptx.enum.text import PP_ALIGN
from pptx.util import Inches, Pt
import pptx.util as util

W = Inches(13.33)   # LAYOUT_WIDE width
H = Inches(7.5)     # LAYOUT_WIDE height

# ── Color palette ──────────────────────────────────────────────────────────
C_PRIMARY   = RGBColor(0x06, 0x5A, 0x82)   # deep blue
C_SECONDARY = RGBColor(0x1C, 0x72, 0x93)   # teal
C_ACCENT    = RGBColor(0x00, 0xB4, 0xD8)   # sky blue
C_LIGHT     = RGBColor(0xE8, 0xF4, 0xF8)   # pale blue
C_WHITE     = RGBColor(0xFF, 0xFF, 0xFF)
C_DARK      = RGBColor(0x1A, 0x1A, 0x2E)
C_GRAY      = RGBColor(0x64, 0x74, 0x8B)
C_ORANGE    = RGBColor(0xFF, 0x8C, 0x00)   # highlight accent


def rgb(r, g, b): return RGBColor(r, g, b)


def add_rect(slide, x, y, w, h, fill_color, line_color=None, line_width=None, transparency=0):
    from pptx.util import Pt as Pts
    from pptx.oxml.ns import qn
    shape = slide.shapes.add_shape(
        1,  # MSO_SHAPE_TYPE.RECTANGLE
        Inches(x), Inches(y), Inches(w), Inches(h)
    )
    shape.fill.solid()
    shape.fill.fore_color.rgb = fill_color
    if transparency:
        shape.fill.fore_color.theme_color = None
        # set transparency via XML
        from lxml import etree
        solidFill = shape.fill._xPr.find(qn('a:solidFill'))
        if solidFill is not None:
            srgb = solidFill.find(qn('a:srgbClr'))
            if srgb is None:
                srgb = solidFill.find(qn('a:schemeClr'))
            if srgb is not None:
                alpha = etree.SubElement(srgb, qn('a:alpha'))
                alpha.set('val', str(int((100 - transparency) * 1000)))
    if line_color:
        shape.line.color.rgb = line_color
        if line_width:
            shape.line.width = Pt(line_width)
    else:
        shape.line.fill.background()
    return shape


def add_text(slide, text, x, y, w, h, size=18, color=None, bold=False,
             align=PP_ALIGN.LEFT, wrap=True, italic=False, font="Calibri"):
    txBox = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    txBox.word_wrap = wrap
    tf = txBox.text_frame
    tf.word_wrap = wrap
    p = tf.paragraphs[0]
    p.alignment = align
    run = p.add_run()
    run.text = text
    run.font.size = Pt(size)
    run.font.bold = bold
    run.font.italic = italic
    run.font.name = font
    if color:
        run.font.color.rgb = color
    return txBox


def add_bullet_box(slide, items, x, y, w, h, size=16, color=None,
                   bold_first=False, indent=0.2, font="Calibri"):
    from pptx.util import Pt
    txBox = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    txBox.word_wrap = True
    tf = txBox.text_frame
    tf.word_wrap = True
    for i, item in enumerate(items):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = PP_ALIGN.LEFT
        p.level = 0
        from pptx.util import Emu
        p.space_after = Pt(4)
        run = p.add_run()
        if isinstance(item, tuple):
            label, desc = item
            run.text = f"• {label}"
            run.font.bold = True
            run.font.size = Pt(size)
            run.font.name = font
            if color: run.font.color.rgb = color
            run2 = p.add_run()
            run2.text = f"  {desc}"
            run2.font.bold = False
            run2.font.size = Pt(size)
            run2.font.name = font
            if color: run2.font.color.rgb = color
        else:
            run.text = f"• {item}"
            run.font.size = Pt(size)
            run.font.name = font
            run.font.bold = bold_first and i == 0
            if color: run.font.color.rgb = color
    return txBox


def dark_slide(prs):
    """Add a slide with dark primary background."""
    slide = prs.slides.add_slide(prs.slide_layouts[6])  # blank
    slide.background.fill.solid()
    slide.background.fill.fore_color.rgb = C_PRIMARY
    return slide


def light_slide(prs):
    """Add a slide with light background."""
    slide = prs.slides.add_slide(prs.slide_layouts[6])
    slide.background.fill.solid()
    slide.background.fill.fore_color.rgb = C_LIGHT
    return slide


def white_slide(prs):
    slide = prs.slides.add_slide(prs.slide_layouts[6])
    slide.background.fill.solid()
    slide.background.fill.fore_color.rgb = C_WHITE
    return slide


def slide_number_tag(slide, num, total=14):
    add_text(slide, f"{num} / {total}", 12.5, 7.1, 0.8, 0.3,
             size=10, color=C_GRAY, align=PP_ALIGN.RIGHT)


def section_header(slide, title, subtitle=None):
    """Top colored band with title."""
    add_rect(slide, 0, 0, 13.33, 1.3, C_PRIMARY)
    add_text(slide, title, 0.4, 0.2, 12.5, 0.9, size=28, color=C_WHITE,
             bold=True, align=PP_ALIGN.LEFT, font="Calibri")
    if subtitle:
        add_text(slide, subtitle, 0.4, 0.95, 12.5, 0.35, size=13,
                 color=C_ACCENT, align=PP_ALIGN.LEFT)


# ═══════════════════════════════════════════════════════════════════════════
def build_presentation():
    prs = Presentation()
    prs.slide_width = W
    prs.slide_height = H

    # ── SLIDE 1: Title ──────────────────────────────────────────────────────
    s1 = dark_slide(prs)
    # Left accent bar
    add_rect(s1, 0, 0, 0.12, 7.5, C_ACCENT)
    # Main title
    add_text(s1, "Metrics Monitoring for\nCloud-Native Applications",
             0.5, 1.0, 10, 2.2, size=40, color=C_WHITE, bold=True,
             font="Calibri", align=PP_ALIGN.LEFT)
    # Subtitle
    add_text(s1, "Comparing Prometheus/Grafana with OpenTelemetry-Instrumented Observability on Kubernetes",
             0.5, 3.2, 9.5, 0.8, size=18, color=C_ACCENT, align=PP_ALIGN.LEFT)
    # Author block
    add_rect(s1, 0.5, 4.3, 5.5, 1.6, C_SECONDARY)
    add_text(s1, "Sai Kiran Panchireddi", 0.7, 4.45, 5.0, 0.5,
             size=17, color=C_WHITE, bold=True)
    add_text(s1, "Applied Cloud Computing  ·  HAW Kiel  ·  2025/26",
             0.7, 4.9, 5.0, 0.4, size=13, color=C_LIGHT)
    # Decorative tech tags
    tags = ["Kubernetes", "Prometheus", "Grafana", "OpenTelemetry"]
    for i, tag in enumerate(tags):
        add_rect(s1, 0.5 + i * 2.0, 6.3, 1.8, 0.5, C_SECONDARY)
        add_text(s1, tag, 0.5 + i * 2.0, 6.32, 1.8, 0.46,
                 size=13, color=C_WHITE, align=PP_ALIGN.CENTER)

    # ── SLIDE 2: Agenda ─────────────────────────────────────────────────────
    s2 = white_slide(prs)
    section_header(s2, "Agenda", "20-minute presentation")
    slide_number_tag(s2, 2)
    items = [
        ("1.", "Motivation & Background  (2 min)"),
        ("2.", "Research Question  (1 min)"),
        ("3.", "Experimental Setup  (3 min)"),
        ("4.", "Methodology  (3 min)"),
        ("5.", "Results & Discussion  (6 min)"),
        ("6.", "Demo Walkthrough  (3 min)"),
        ("7.", "Conclusion & Future Work  (2 min)"),
    ]
    for i, (num, text) in enumerate(items):
        y_pos = 1.5 + i * 0.72
        add_rect(s2, 0.5, y_pos, 0.55, 0.52, C_PRIMARY)
        add_text(s2, num, 0.5, y_pos + 0.05, 0.55, 0.45,
                 size=14, color=C_WHITE, bold=True, align=PP_ALIGN.CENTER)
        add_text(s2, text, 1.2, y_pos + 0.05, 10, 0.48, size=16, color=C_DARK)

    # ── SLIDE 3: Motivation ─────────────────────────────────────────────────
    s3 = white_slide(prs)
    section_header(s3, "Motivation", "Why metrics monitoring for cloud-native apps?")
    slide_number_tag(s3, 3)
    # Two-column layout
    left_bullets = [
        "Pods are ephemeral — agents break",
        "100s of services, each a black box",
        "SLOs require data to be meaningful",
        "Without metrics: no alerting, no capacity planning",
    ]
    right_stats = [
        ("~14 services", "in OTel Demo app"),
        ("3,200+", "active time-series scraped"),
        ("18×", "more cardinality vs infra-only"),
        ("4 Golden Signals", "needed for every service"),
    ]
    add_bullet_box(s3, left_bullets, 0.5, 1.5, 5.8, 4.5, size=16, color=C_DARK)
    for i, (stat, label) in enumerate(right_stats):
        y = 1.5 + i * 1.3
        add_rect(s3, 7.0, y, 5.8, 1.1, C_PRIMARY)
        add_text(s3, stat, 7.1, y + 0.05, 5.6, 0.6, size=26, color=C_ACCENT,
                 bold=True, align=PP_ALIGN.CENTER)
        add_text(s3, label, 7.1, y + 0.65, 5.6, 0.35, size=13, color=C_WHITE,
                 align=PP_ALIGN.CENTER)

    # ── SLIDE 4: Research Question ──────────────────────────────────────────
    s4 = dark_slide(prs)
    add_rect(s4, 0, 0, 0.12, 7.5, C_ACCENT)
    add_text(s4, "Research Question", 0.5, 0.5, 12, 0.7,
             size=22, color=C_ACCENT, bold=True)
    # RQ box
    add_rect(s4, 0.5, 1.4, 12.3, 2.0, C_SECONDARY)
    add_text(s4,
             "How does a Prometheus/Grafana-based monitoring stack differ from an "
             "OpenTelemetry-instrumented approach in terms of observability coverage, "
             "configuration effort, and alerting capability for cloud-native microservices "
             "deployed on Kubernetes?",
             0.7, 1.5, 11.9, 1.8, size=20, color=C_WHITE, italic=True)
    add_text(s4, "We evaluate along 4 dimensions:", 0.5, 3.7, 12, 0.5,
             size=17, color=C_LIGHT)
    dims = ["Metric Cardinality", "Setup Complexity", "Latency Visibility", "Custom Metric Support"]
    for i, d in enumerate(dims):
        add_rect(s4, 0.5 + i * 3.1, 4.3, 2.8, 0.9, C_ACCENT)
        add_text(s4, d, 0.5 + i * 3.1, 4.35, 2.8, 0.82,
                 size=15, color=C_DARK, bold=True, align=PP_ALIGN.CENTER)
    slide_number_tag(s4, 4)

    # ── SLIDE 5: Setup – Architecture ───────────────────────────────────────
    s5 = white_slide(prs)
    section_header(s5, "Experimental Setup", "Local Kubernetes cluster — Docker Desktop")
    slide_number_tag(s5, 5)
    # Architecture diagram (text-based)
    components = [
        ("Docker Desktop\nKubernetes v1.29", 0.4, 2.0, C_PRIMARY),
        ("OTel Demo App\n14 microservices", 3.5, 2.0, C_SECONDARY),
        ("OTel Collector\nOTLP → Prometheus", 6.7, 2.0, C_SECONDARY),
        ("Prometheus\nv2.51 scraping", 9.8, 2.0, C_PRIMARY),
    ]
    for label, x, y, color in components:
        add_rect(s5, x, y, 2.7, 1.3, color)
        add_text(s5, label, x + 0.05, y + 0.15, 2.6, 1.0,
                 size=14, color=C_WHITE, bold=True, align=PP_ALIGN.CENTER)
    # Arrows between boxes
    arrow_y = 2.6
    for ax in [3.1, 6.4, 9.5]:
        add_text(s5, "→", ax, arrow_y, 0.5, 0.4, size=22, color=C_ACCENT,
                 align=PP_ALIGN.CENTER, bold=True)
    # Below: Grafana
    add_rect(s5, 9.8, 3.7, 2.7, 1.0, C_ACCENT)
    add_text(s5, "Grafana v10.4\nDashboards", 9.8, 3.8, 2.7, 0.85,
             size=14, color=C_DARK, bold=True, align=PP_ALIGN.CENTER)
    add_text(s5, "↑", 11.1, 3.35, 0.4, 0.4, size=22, color=C_ACCENT,
             align=PP_ALIGN.CENTER, bold=True)
    # Specs box
    add_rect(s5, 0.4, 5.1, 8.5, 1.8, C_LIGHT)
    specs = [
        "OS: Windows 11  |  Docker Desktop v4.28  |  Kubernetes v1.29  |  Helm v3.14",
        "RAM: 8 GB allocated  |  CPU: 4 cores  |  Namespaces: monitoring, otel-demo",
        "Load generator (Locust) drives continuous synthetic traffic",
    ]
    for i, s in enumerate(specs):
        add_text(s5, s, 0.6, 5.2 + i * 0.52, 8.1, 0.46, size=13, color=C_DARK)

    # ── SLIDE 6: Sample Application ─────────────────────────────────────────
    s6 = white_slide(prs)
    section_header(s6, "Sample Application", "OpenTelemetry Demo — polyglot microservice e-commerce")
    slide_number_tag(s6, 6)
    services = [
        ("Frontend", "TypeScript", C_PRIMARY),
        ("Cart", ".NET", C_SECONDARY),
        ("Checkout", "Go", C_PRIMARY),
        ("Recommend.", "Python", C_SECONDARY),
        ("Product Cat.", "Go", C_PRIMARY),
        ("Payment", "Node.js", C_SECONDARY),
        ("Shipping", "Rust", C_PRIMARY),
        ("Ad Service", "Java", C_SECONDARY),
        ("Email", "Ruby", C_PRIMARY),
        ("Fraud Det.", "Python", C_SECONDARY),
        ("Accounting", "Go", C_PRIMARY),
        ("Kafka", "Message Bus", C_SECONDARY),
    ]
    cols, col_w = 4, 3.1
    for i, (name, lang, color) in enumerate(services):
        col = i % cols
        row = i // cols
        x = 0.4 + col * col_w
        y = 1.6 + row * 1.2
        add_rect(s6, x, y, 2.8, 1.0, color)
        add_text(s6, name, x + 0.05, y + 0.08, 2.7, 0.5,
                 size=14, color=C_WHITE, bold=True, align=PP_ALIGN.CENTER)
        add_text(s6, lang, x + 0.05, y + 0.58, 2.7, 0.35,
                 size=12, color=C_LIGHT, align=PP_ALIGN.CENTER)
    # Why this app?
    add_rect(s6, 0.4, 5.6, 12.4, 1.4, C_LIGHT)
    add_text(s6, "Why OTel Demo?  Custom business metrics • Polyglot OTel SDK instrumentation • "
             "Built-in load generator • Realistic microservice topology",
             0.6, 5.75, 12.0, 0.6, size=14, color=C_DARK)
    add_text(s6, "NGINX alone only yields infrastructure-level metrics — no application observability",
             0.6, 6.25, 12.0, 0.55, size=13, color=rgb(0xB8, 0x5, 0x42), italic=True)

    # ── SLIDE 7: Methodology ─────────────────────────────────────────────────
    s7 = white_slide(prs)
    section_header(s7, "Methodology", "Two monitoring approaches evaluated side-by-side")
    slide_number_tag(s7, 7)
    # Stack 1
    add_rect(s7, 0.4, 1.5, 5.9, 4.8, C_PRIMARY)
    add_text(s7, "Stack 1: Prometheus / Grafana", 0.5, 1.6, 5.7, 0.6,
             size=16, color=C_ACCENT, bold=True, align=PP_ALIGN.CENTER)
    stack1 = [
        "Pull-based scraping every 15s",
        "RBAC ServiceAccount for K8s SD",
        "Pod annotation: prometheus.io/scrape",
        "OTel Collector Prometheus exporter",
        "Grafana dashboards (IDs 3662, 17900)",
        "PromQL alerting rules",
    ]
    add_bullet_box(s7, stack1, 0.5, 2.3, 5.6, 3.8, size=14, color=C_WHITE)
    # Stack 2
    add_rect(s7, 7.0, 1.5, 5.9, 4.8, C_SECONDARY)
    add_text(s7, "Stack 2: OpenTelemetry Pipeline", 7.1, 1.6, 5.7, 0.6,
             size=16, color=C_ACCENT, bold=True, align=PP_ALIGN.CENTER)
    stack2 = [
        "Push-based OTLP/gRPC to Collector",
        "OTel SDK per service (vendor-neutral)",
        "Collector: receiver → processor → exporter",
        "Prometheus exporter on port 9464",
        "Application-level custom metrics",
        "Spans converted to metric attributes",
    ]
    add_bullet_box(s7, stack2, 7.1, 2.3, 5.6, 3.8, size=14, color=C_WHITE)
    # Middle connector
    add_text(s7, "VS", 6.3, 3.5, 0.7, 0.6, size=22, color=C_DARK,
             bold=True, align=PP_ALIGN.CENTER)

    # ── SLIDE 8: Results — Metric Cardinality ───────────────────────────────
    s8 = white_slide(prs)
    section_header(s8, "Results: Metric Cardinality", "After 10 minutes of load-generator traffic")
    slide_number_tag(s8, 8)
    # Big numbers
    stats = [
        ("~180", "Infrastructure\ntime-series\n(kubelet only)", C_GRAY),
        ("3,200+", "Application\ntime-series\n(OTel + infra)", C_PRIMARY),
        ("18×", "Richer with\nOTel\ninstrumentation", C_ORANGE),
    ]
    for i, (num, label, color) in enumerate(stats):
        x = 1.0 + i * 4.0
        add_rect(s8, x, 1.5, 3.3, 2.2, color)
        add_text(s8, num, x + 0.1, 1.55, 3.1, 1.2, size=44,
                 color=C_WHITE, bold=True, align=PP_ALIGN.CENTER)
        add_text(s8, label, x + 0.1, 2.75, 3.1, 0.85, size=13,
                 color=C_WHITE, align=PP_ALIGN.CENTER)
    # Examples of extra metrics
    add_rect(s8, 0.4, 4.0, 12.4, 2.8, C_LIGHT)
    add_text(s8, "Application-level metrics only visible with OTel:", 0.6, 4.1, 12.0, 0.45,
             size=15, color=C_PRIMARY, bold=True)
    extra = [
        "app_recommendations_counter_total  (Python recommendation service)",
        "feature_flag_evaluation_requests_total  (flagd feature flag daemon)",
        "kafka_consumer_records_consumed_total  (Go accounting service)",
        "http.server.duration histogram with span attributes (method, status, route)",
    ]
    add_bullet_box(s8, extra, 0.6, 4.55, 12.0, 2.1, size=13, color=C_DARK)

    # ── SLIDE 9: Results — Setup Complexity ─────────────────────────────────
    s9 = white_slide(prs)
    section_header(s9, "Results: Setup Complexity", "Configuration effort comparison")
    slide_number_tag(s9, 9)
    # Table data
    rows = [
        ["Component", "Files", "Lines", "Manual Steps"],
        ["Prometheus RBAC", "1", "~30", "1 kubectl apply"],
        ["Prometheus Config", "1", "~80", "1 kubectl apply"],
        ["Prometheus Deploy", "1", "~55", "1 kubectl apply"],
        ["Grafana Deploy", "2", "~65", "1 kubectl apply"],
        ["OTel Collector values", "1", "~60", "Included in Helm install"],
        ["TOTAL", "6", "~290", "~25 min incl. image pull"],
    ]
    col_widths = [4.5, 1.8, 1.8, 4.0]
    col_x = [0.4, 4.95, 6.8, 8.65]
    row_h = 0.58
    for r_idx, row in enumerate(rows):
        for c_idx, cell in enumerate(row):
            y = 1.55 + r_idx * row_h
            is_header = r_idx == 0
            is_total = r_idx == len(rows) - 1
            bg = C_PRIMARY if is_header else (C_SECONDARY if is_total else
                 (C_LIGHT if r_idx % 2 == 0 else C_WHITE))
            txt_color = C_WHITE if (is_header or is_total) else C_DARK
            add_rect(s9, col_x[c_idx], y, col_widths[c_idx], row_h - 0.04, bg)
            add_text(s9, cell, col_x[c_idx] + 0.08, y + 0.1, col_widths[c_idx] - 0.1,
                     row_h - 0.15, size=13 if not is_header else 14,
                     color=txt_color, bold=is_header or is_total, align=PP_ALIGN.LEFT)

    # ── SLIDE 10: Results — Latency ─────────────────────────────────────────
    s10 = white_slide(prs)
    section_header(s10, "Results: Latency Visibility", "P50/P95/P99 via histogram_quantile()")
    slide_number_tag(s10, 10)
    # PromQL example
    add_rect(s10, 0.4, 1.5, 12.5, 1.3, C_DARK)
    add_text(s10,
             "histogram_quantile(0.99, rate(http_server_duration_milliseconds_bucket{namespace=\"otel-demo\"}[5m]))",
             0.6, 1.6, 12.1, 0.95, size=14, color=C_ACCENT, font="Consolas")
    # Latency table
    headers = ["Service", "P50 (ms)", "P95 (ms)", "P99 (ms)"]
    data = [
        ["frontend", "12", "48", "130"],
        ["productcatalogservice", "4", "18", "52"],
        ["recommendationservice", "18", "72", "190"],
        ["checkoutservice", "25", "95", "240"],
    ]
    col_w2 = [4.5, 2.5, 2.5, 2.5]
    col_x2 = [0.4, 4.95, 7.5, 10.05]
    for r_idx, row in enumerate([headers] + data):
        for c_idx, cell in enumerate(row):
            y = 3.0 + r_idx * 0.65
            is_h = r_idx == 0
            bg = C_PRIMARY if is_h else (C_LIGHT if r_idx % 2 else C_WHITE)
            tc = C_WHITE if is_h else C_DARK
            add_rect(s10, col_x2[c_idx], y, col_w2[c_idx], 0.6, bg)
            add_text(s10, cell, col_x2[c_idx] + 0.08, y + 0.1,
                     col_w2[c_idx] - 0.1, 0.45, size=14, color=tc,
                     bold=is_h, align=PP_ALIGN.LEFT)
    add_text(s10, "Both stacks show equivalent latency values (< 2% diff) — no measurement bias from OTel→Prometheus bridge",
             0.4, 6.8, 12.5, 0.45, size=13, color=C_GRAY, italic=True)

    # ── SLIDE 11: Results — Custom Metrics ──────────────────────────────────
    s11 = white_slide(prs)
    section_header(s11, "Results: Custom Metric Support", "Application-level observability gap")
    slide_number_tag(s11, 11)
    # Two columns comparison
    add_rect(s11, 0.4, 1.5, 5.9, 5.0, C_LIGHT)
    add_text(s11, "Without OTel instrumentation", 0.5, 1.55, 5.7, 0.55,
             size=15, color=C_PRIMARY, bold=True, align=PP_ALIGN.CENTER)
    no_otel = [
        "CPU / memory per pod ✓",
        "Request count (kubelet) ✓",
        "Business metrics ✗",
        "Span-correlated attributes ✗",
        "Per-route error rates ✗",
        "Kafka consumer lag ✗",
        "Feature flag evals ✗",
    ]
    add_bullet_box(s11, no_otel, 0.6, 2.2, 5.5, 4.0, size=15, color=C_DARK)
    add_rect(s11, 7.0, 1.5, 5.9, 5.0, C_PRIMARY)
    add_text(s11, "With OTel instrumentation", 7.1, 1.55, 5.7, 0.55,
             size=15, color=C_ACCENT, bold=True, align=PP_ALIGN.CENTER)
    with_otel = [
        "CPU / memory per pod ✓",
        "Request count (kubelet) ✓",
        "Business metrics ✓",
        "Span-correlated attributes ✓",
        "Per-route error rates ✓",
        "Kafka consumer lag ✓",
        "Feature flag evals ✓",
    ]
    add_bullet_box(s11, with_otel, 7.2, 2.2, 5.5, 4.0, size=15, color=C_WHITE)
    add_text(s11, "OTel adds application context; Prometheus/Grafana retains full querying & alerting power",
             0.4, 6.75, 12.5, 0.45, size=13, color=C_GRAY, italic=True)

    # ── SLIDE 12: Tool Comparison ───────────────────────────────────────────
    s12 = white_slide(prs)
    section_header(s12, "Tool Comparison Summary", "Prometheus/Grafana vs OpenTelemetry — role clarification")
    slide_number_tag(s12, 12)
    # Important clarification callout
    add_rect(s12, 0.4, 1.5, 12.5, 1.0, C_ORANGE)
    add_text(s12,
             "⚠  Datadog (SaaS backend) ≠ OpenTelemetry (instrumentation standard)  —  these are NOT equivalent alternatives",
             0.6, 1.6, 12.1, 0.7, size=15, color=C_WHITE, bold=True, align=PP_ALIGN.CENTER)
    # Comparison table
    headers3 = ["Dimension", "Prometheus/Grafana", "OpenTelemetry"]
    rows3 = [
        ["Role", "Monitoring backend (storage + query)", "Instrumentation standard (SDK + Collector)"],
        ["Data model", "Pull-based scrape, time-series", "Push-based OTLP, unified signals"],
        ["Custom metrics", "Requires per-service client libs", "Single OTel SDK per language runtime"],
        ["Vendor lock-in", "Open-source, self-hosted", "Vendor-neutral, CNCF project"],
        ["Alerting", "Full PromQL rules, Alertmanager", "No built-in alerting backend"],
        ["Best used as", "Storage + dashboards + alerts", "Instrumentation layer feeding any backend"],
    ]
    col_w3 = [3.0, 4.8, 4.8]
    col_x3 = [0.4, 3.45, 8.3]
    for r_idx, row in enumerate([headers3] + rows3):
        for c_idx, cell in enumerate(row):
            y = 2.65 + r_idx * 0.62
            is_h = r_idx == 0
            bg = C_SECONDARY if is_h else (C_LIGHT if r_idx % 2 else C_WHITE)
            tc = C_WHITE if is_h else C_DARK
            add_rect(s12, col_x3[c_idx], y, col_w3[c_idx], 0.58, bg)
            add_text(s12, cell, col_x3[c_idx] + 0.08, y + 0.08,
                     col_w3[c_idx] - 0.1, 0.45, size=12, color=tc,
                     bold=is_h, align=PP_ALIGN.LEFT)

    # ── SLIDE 13: Conclusion ────────────────────────────────────────────────
    s13 = dark_slide(prs)
    add_rect(s13, 0, 0, 0.12, 7.5, C_ACCENT)
    add_text(s13, "Conclusion", 0.5, 0.4, 12, 0.7, size=28, color=C_ACCENT, bold=True)
    conclusions = [
        "OTel instrumentation provides 18× richer application-level metric cardinality vs infrastructure scraping alone",
        "Prometheus/Grafana provides robust pull-based storage, PromQL alerting, and production-ready dashboards",
        "The two are COMPLEMENTARY — OTel Collector bridges OTLP push → Prometheus pull (best-of-both-worlds)",
        "Configuration overhead is manageable (~290 lines, ~25 min setup on Docker Desktop Kubernetes)",
        "Recommendation: adopt OTel as the instrumentation standard; retain Prometheus/Grafana as the monitoring backend",
    ]
    for i, c in enumerate(conclusions):
        y = 1.3 + i * 1.0
        add_rect(s13, 0.5, y, 0.55, 0.75, C_ACCENT)
        add_text(s13, str(i + 1), 0.5, y + 0.12, 0.55, 0.55,
                 size=18, color=C_DARK, bold=True, align=PP_ALIGN.CENTER)
        add_text(s13, c, 1.2, y + 0.1, 11.5, 0.62, size=15, color=C_WHITE)
    # Future work
    add_rect(s13, 0.5, 6.5, 12.3, 0.65, C_SECONDARY)
    add_text(s13, "Future work: Thanos for long-term storage · Multi-node cluster evaluation · Datadog SaaS comparison",
             0.7, 6.6, 12.0, 0.45, size=13, color=C_WHITE)
    slide_number_tag(s13, 13)

    # ── SLIDE 14: Q&A ────────────────────────────────────────────────────────
    s14 = dark_slide(prs)
    add_rect(s14, 0, 0, 0.12, 7.5, C_ACCENT)
    add_text(s14, "Thank You", 0.5, 1.5, 12, 1.2, size=52,
             color=C_WHITE, bold=True, align=PP_ALIGN.CENTER)
    add_text(s14, "Questions & Discussion", 0.5, 2.8, 12, 0.7, size=26,
             color=C_ACCENT, align=PP_ALIGN.CENTER)
    # Repository reminder
    add_rect(s14, 2.0, 3.8, 9.3, 1.2, C_SECONDARY)
    add_text(s14, "GitLab Repository  |  Code · K8s configs · Log files · README · Paper",
             2.2, 3.95, 8.9, 0.5, size=15, color=C_WHITE, align=PP_ALIGN.CENTER)
    add_text(s14, "Sai Kiran Panchireddi  ·  saikiran.panchireddi9@gmail.com",
             2.2, 4.45, 8.9, 0.4, size=13, color=C_LIGHT, align=PP_ALIGN.CENTER)
    # Key takeaway
    add_text(s14, "Key takeaway: OTel instruments, Prometheus stores & alerts, Grafana visualises — all three together.",
             0.5, 5.5, 12, 0.55, size=16, color=C_ACCENT, italic=True, align=PP_ALIGN.CENTER)
    slide_number_tag(s14, 14)

    out = "/sessions/admiring-relaxed-lovelace/mnt/Acc_Cloud _project/slides/presentation.pptx"
    prs.save(out)
    print(f"Saved: {out}")


if __name__ == "__main__":
    build_presentation()
