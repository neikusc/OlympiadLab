"""Index the personal contest PDF archive and preserve the original booklets."""

import json
import hashlib
import re
import shutil
import sys
from pathlib import Path


SERIES = {
    "cemc-bcc-grade-5-6": ("Beaver Computing Challenge", "Computing", "5–6"),
    "math-kangaroo-usa-grade-5-6": ("Math Kangaroo USA", "Mathematics", "5–6"),
}

BEAVER_KEYS = json.loads(Path(__file__).with_name("beaver-keys.json").read_text(encoding="utf-8"))


def check_pdf(path):
    with path.open("rb") as source:
        if source.read(5) != b"%PDF-":
            raise ValueError(f"Invalid PDF: {path}")


def digest(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def answer_sheet(series, year, paper, solutions, paper_digest):
    if series == "cemc-bcc-grade-5-6" and year in BEAVER_KEYS:
        key = BEAVER_KEYS[year]
        if paper_digest != key["problemsSHA256"] or not solutions.is_file() or digest(solutions) != key["solutionsSHA256"]:
            raise ValueError(f"The checked booklet or solution key has changed: {paper.parent}")
        return {"choices": list("ABCD"), "questionPages": key["questionPages"], "answerKey": list(key["answers"])}

    metadata = paper.with_name("contest.json")
    if metadata.is_file():
        data = json.loads(metadata.read_text(encoding="utf-8"))
        if data.get("source", {}).get("sha256") != paper_digest:
            raise ValueError(f"The question metadata does not match {paper}")
        questions = data["questions"]
        options = [choice["id"] for choice in questions[0]["choices"]] if questions else []
        if (not options or [question["number"] for question in questions] != list(range(1, len(questions) + 1))
                or any([choice["id"] for choice in question["choices"]] != options or question["source_page"] < 1
                       for question in questions)):
            raise ValueError(f"Inconsistent answer sheet in {metadata}")
        return {"choices": options, "questionPages": [question["source_page"] - 1 for question in questions]}
    return {}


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
        paper_digest = digest(paper)
        contests.append({
            "id": contest_id, "title": title, "subject": subject, "year": int(folder.name),
            "grades": grades, "hasSolutions": solutions.is_file(), "documentDigest": paper_digest,
            **answer_sheet(series.name, folder.name, paper, solutions, paper_digest),
        })
    contests.sort(key=lambda contest: (contest["subject"], contest["title"], -contest["year"]))
    (destination / "index.json").write_text(json.dumps(contests, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Bundled {len(contests)} contests from {source}")


if __name__ == "__main__":
    try:
        stage(Path(sys.argv[1]), Path(sys.argv[2]))
    except (OSError, ValueError) as error:
        raise SystemExit(str(error)) from error
