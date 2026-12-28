#!/usr/bin/env python3
"""Generate simple fictional PDF documents for the promo student's wallet.

Outputs to promo/.local/docs-src/ (gitignored):
  offer-letter.pdf, resume.pdf, insurance-letter.pdf
"""
import pathlib

from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / ".local" / "docs-src"
FONTS = ROOT.parent / "assets" / "fonts"

W, H = 1240, 1754  # A4 at 150 dpi
INK = (15, 42, 74)
MUTED = (92, 111, 134)
BLUE = (37, 99, 235)
PAPER = (255, 255, 255)


def font(name, size):
    path = FONTS / name
    if path.exists():
        return ImageFont.truetype(str(path), size)
    return ImageFont.load_default()


def base_page(title, subtitle):
    img = Image.new("RGB", (W, H), PAPER)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 140], fill=BLUE)
    d.text((80, 44), title, font=font("Fredoka-600.ttf", 52), fill=PAPER)
    d.text((80, 180), subtitle, font=font("Nunito-600.ttf", 30), fill=MUTED)
    return img, d


def body_lines(d, start_y, lines, gap=52, size=28):
    f = font("Nunito-400.ttf", size)
    y = start_y
    for line in lines:
        d.text((80, y), line, font=f, fill=INK)
        y += gap
    return y


def footer(d, text):
    d.text((80, H - 120), text, font=font("Nunito-400.ttf", 22), fill=MUTED)


def make_offer_letter():
    img, d = base_page("INTRA Offer Letter", "Petronas Digital · Internship Placement 2027")
    y = body_lines(d, 270, [
        "Date: 24 November 2026",
        "",
        "To: Nur Aisya binti Rahman",
        "Programme: Bachelor of Software Engineering (BSE)",
        "",
        "Dear Nur Aisya,",
        "",
        "We are pleased to offer you the position of Software Engineering Intern",
        "with Petronas Digital for the INTRA placement period.",
        "",
        "Start date: 5 January 2027",
        "Duration: 18 weeks",
        "Reporting to: Talent & Engineering Operations",
        "",
        "Please confirm acceptance with your university coordinator before",
        "your first day. Bring a copy of this letter to the onboarding desk.",
    ])
    footer(d, "Fictional document generated for the INTRA Buddy promo video.")
    img.save(OUT_DIR / "offer-letter.pdf", "PDF", resolution=150)


def make_resume():
    img, d = base_page("Resume", "Nur Aisya binti Rahman · Software Engineering")
    y = body_lines(d, 270, [
        "EDUCATION",
        "Bachelor of Software Engineering (BSE) — UniKL MIIT",
        "Expected graduation: 2027",
        "",
        "EXPERIENCE",
        "Mobile Development Club, UniKL — Project Lead (2025 - present)",
        "Built a campus event app with Flutter and Supabase.",
        "",
        "SKILLS",
        "Flutter · Dart · Supabase · PostgreSQL · Git · UI Design",
        "",
        "PROJECTS",
        "INTRA Buddy — student internship companion app (FYP)",
        "Logbook tracking, document wallet and assistant chatbot.",
    ])
    footer(d, "Fictional document generated for the INTRA Buddy promo video.")
    img.save(OUT_DIR / "resume.pdf", "PDF", resolution=150)


def make_insurance_letter():
    img, d = base_page("Insurance Coverage Letter", "Student Internship Protection Plan")
    y = body_lines(d, 270, [
        "Certificate No.: SIP-2026-004512",
        "Insured: Nur Aisya binti Rahman",
        "",
        "This letter confirms that the student named above is covered under",
        "the internship protection plan for the duration of the INTRA",
        "placement at Petronas Digital (5 January 2027 - 11 May 2027).",
        "",
        "Coverage includes:",
        "  - Personal accident protection",
        "  - Emergency medical assistance",
        "  - Commuting coverage",
        "",
        "For claims or enquiries, contact your faculty coordinator.",
    ])
    footer(d, "Fictional document generated for the INTRA Buddy promo video.")
    img.save(OUT_DIR / "insurance-letter.pdf", "PDF", resolution=150)


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    make_offer_letter()
    make_resume()
    make_insurance_letter()
    for name in ("offer-letter.pdf", "resume.pdf", "insurance-letter.pdf"):
        p = OUT_DIR / name
        print(f"wrote {p} ({p.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
