"""Build a question-by-question contest library from local source materials."""

import json
import hashlib
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


SERIES = {
    "cemc-bcc-grade-5-6": ("Beaver Computing Challenge", "Computing", "5–6"),
    "math-kangaroo-usa-grade-5-6": ("Math Kangaroo USA", "Mathematics", "5–6"),
}

BEAVER_KEYS = json.loads(Path(__file__).with_name("beaver-keys.json").read_text(encoding="utf-8"))
KANGAROO_KEY = json.loads(Path(__file__).with_name("kangaroo-2025-key.json").read_text(encoding="utf-8"))
RENDERER = Path(__file__).with_name("extract-beaver-questions.swift")


def check_pdf(path):
    with path.open("rb") as source:
        if source.read(5) != b"%PDF-":
            raise ValueError(f"Invalid PDF: {path}")


def digest(path):
    checksum = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1 << 20), b""):
            checksum.update(block)
    return checksum.hexdigest()


def copy_figure(folder, target, path, alt):
    native_path = Path(path)
    if (native_path.is_absolute() or len(native_path.parts) != 2 or native_path.parts[0] != "figures"
            or native_path.suffix.lower() != ".png"):
        raise ValueError(f"Unexpected figure path: {path}")
    name = native_path.name
    source = folder / native_path
    with source.open("rb") as image:
        if image.read(8) != b"\x89PNG\r\n\x1a\n":
            raise ValueError(f"Invalid question image: {source}")
    shutil.copyfile(source, target / name)
    return {"file": name, "alt": alt}


def beaver_questions(paper, target, pages, paper_digest, cache):
    rendered = cache / f"{paper_digest}-{digest(RENDERER)}"
    if not rendered.is_dir():
        with tempfile.TemporaryDirectory(dir=cache) as temporary:
            output = Path(temporary) / "questions"
            output.mkdir()
            renderer = cache / f"beaver-renderer-{digest(RENDERER)}"
            if not renderer.is_file():
                temporary_renderer = Path(temporary) / "renderer"
                subprocess.run(["/usr/bin/xcrun", "swiftc", "-O", "-module-cache-path", str(cache / "modules"),
                                str(RENDERER), "-o", str(temporary_renderer)], check=True)
                temporary_renderer.replace(renderer)
            plan = [{"pdf": str(paper), "destination": str(output), "pages": pages}]
            subprocess.run([str(renderer)], input=json.dumps(plan), text=True, check=True)
            output.replace(rendered)
    questions = []
    for index in range(len(pages)):
        stem = f"question-{index + 1}"
        image = stem + ".png"
        shutil.copyfile(rendered / image, target / image)
        page_text = (rendered / (stem + ".txt")).read_text(encoding="utf-8").strip()
        questions.append({"artwork": {"file": image, "alt": page_text},
                          "choices": [{"id": letter} for letter in "ABCD"]})
    return questions


def answer_sheet(series, year, paper, solutions, paper_digest, target, cache):
    if series == "cemc-bcc-grade-5-6" and year in BEAVER_KEYS:
        key = BEAVER_KEYS[year]
        if paper_digest != key["problemsSHA256"] or not solutions.is_file() or digest(solutions) != key["solutionsSHA256"]:
            raise ValueError(f"The checked booklet or solution key has changed: {paper.parent}")
        questions = beaver_questions(paper, target, key["questionPages"], paper_digest, cache)
        return {"choices": list("ABCD"), "questions": questions, "answerKey": list(key["answers"])}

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
        native_questions = []
        for question in questions:
            choices = []
            for option in question["choices"]:
                choice = {"id": option["id"], "text": option.get("text")}
                if option.get("image"):
                    choice["figure"] = copy_figure(paper.parent, target, option["image"], f"Illustration for choice {option['id']}")
                if not (choice.get("text") or choice.get("figure")):
                    raise ValueError(f"Missing choice content in {metadata}, question {question['number']}")
                choices.append(choice)
            figures = [copy_figure(paper.parent, target, figure["file"], figure.get("alt") or "Question illustration")
                       for figure in question["figures"]]
            if not question["statement"].strip():
                raise ValueError(f"Missing question statement in {metadata}, question {question['number']}")
            native_questions.append({"statement": question["statement"], "figures": figures, "choices": choices})
        bundle = {"choices": options, "questions": native_questions}
        if series == "math-kangaroo-usa-grade-5-6" and year == "2025":
            if paper_digest != KANGAROO_KEY["problemsSHA256"]:
                raise ValueError(f"The checked Math Kangaroo booklet changed: {paper}")
            bundle["answerKey"] = list(KANGAROO_KEY["answers"])
        return bundle
    raise ValueError(f"No individual question content is available for {paper}")


def stage(source, destination, cache):
    contests = []
    known_ids = set()
    papers = sorted(source.rglob("problems.pdf"))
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
        check_pdf(paper)
        paper_digest = digest(paper)
        sheet = answer_sheet(series.name, folder.name, paper, solutions, paper_digest, target, cache)
        if "answerKey" in sheet and (len(sheet["answerKey"]) != len(sheet["questions"])
                                     or not set(sheet["answerKey"]) <= set(sheet["choices"])):
            raise ValueError(f"Invalid answer key for {paper}")
        contests.append({
            "id": contest_id, "title": title, "subject": subject, "year": int(folder.name),
            "grades": grades, "documentDigest": paper_digest, **sheet,
        })
    contests.sort(key=lambda contest: (contest["subject"], contest["title"], -contest["year"]))
    (destination / "index.json").write_text(json.dumps(contests, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Bundled {len(contests)} contests from {source}")


def stage_build_resources(source, destination, scratch):
    if destination.name != "ContestArchive":
        raise ValueError(f"Expected a generated ContestArchive directory, got {destination}")
    scratch.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=scratch) as directory:
        staged = Path(directory) / "ContestArchive"
        stage(source, staged, scratch)
        if destination.is_symlink():
            destination.unlink()
        elif destination.exists():
            shutil.rmtree(destination)
        shutil.move(str(staged), str(destination))


if __name__ == "__main__":
    try:
        stage_build_resources(*(Path(argument) for argument in sys.argv[1:]))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error)) from error
