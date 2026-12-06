"""Index the personal contest PDF archive and preserve the original booklets."""

import json
import re
import shutil
import sys
from pathlib import Path


SERIES = {
    "cemc-bcc-grade-5-6": ("Beaver Computing Challenge", "Computing", "5–6"),
    "math-kangaroo-usa-grade-5-6": ("Math Kangaroo USA", "Mathematics", "5–6"),
}


def check_pdf(path):
    with path.open("rb") as source:
        if source.read(5) != b"%PDF-":
            raise ValueError(f"Invalid PDF: {path}")


def stage(source, destination):
    contests = []
    known_ids = set()
    papers = sorted(source.rglob("problems.pdf"))
    if not papers:
        raise ValueError(f"No contest booklets found under {source}")
    destination.mkdir(parents=True)
    for paper in papers:
        folder = paper.parent
        series = folder.parent
        if not re.fullmatch(r"[0-9]{4}", folder.name):
            raise ValueError(f"Expected a four-digit contest year in {folder}")
        contest_id = re.sub(r"[^a-z0-9]+", "-", f"{series.name}-{folder.name}".lower()).strip("-")
        if contest_id in known_ids:
            raise ValueError(f"Duplicate contest ID: {contest_id}")
        known_ids.add(contest_id)
        title, subject, grades = SERIES.get(series.name, (series.name.replace("-", " ").title(), "Other", "Unspecified"))
        target = destination / contest_id
        target.mkdir()
        solutions = folder / "solutions.pdf"
        for booklet in [paper, solutions] if solutions.is_file() else [paper]:
            check_pdf(booklet)
            shutil.copyfile(booklet, target / booklet.name)
        for source_readme, name in [(series / "README.md", "series-source.md"), (folder / "README.md", "contest-source.md")]:
            if source_readme.is_file():
                shutil.copyfile(source_readme, target / name)
        contests.append({
            "id": contest_id, "title": title, "subject": subject, "year": int(folder.name),
            "grades": grades, "hasSolutions": solutions.is_file(),
        })
    contests.sort(key=lambda contest: (contest["subject"], contest["title"], -contest["year"]))
    (destination / "index.json").write_text(json.dumps(contests, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Bundled {len(contests)} contests from {source}")


if __name__ == "__main__":
    try:
        stage(Path(sys.argv[1]), Path(sys.argv[2]))
    except (OSError, ValueError) as error:
        raise SystemExit(str(error)) from error
