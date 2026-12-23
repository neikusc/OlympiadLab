"""Build a question-by-question contest library from local source materials."""

import json
import hashlib
import re
import shutil
import subprocess
import sys
import tempfile
from fractions import Fraction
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


def numeric_rule(question):
    def number(value):
        if not isinstance(value, str):
            raise ValueError("Numeric answer keys must be strings")
        token = value.strip()
        if re.fullmatch(r"[+-]?[0-9]{1,12}\s*/\s*[+-]?[0-9]{1,12}", token):
            numerator, denominator = token.split("/")
            if int(denominator) == 0:
                raise ValueError("Numeric answer key has a zero denominator")
            return Fraction(int(numerator), int(denominator))
        if re.fullmatch(r"[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)", token) and sum(c.isdigit() for c in token) <= 12:
            return Fraction(token)
        raise ValueError(f"Invalid numeric answer key: {value}")

    accepted = question.get("accepted")
    if not isinstance(accepted, list) or not accepted or question.get("choices"):
        raise ValueError("A numeric question requires accepted values and an empty choice list")
    for value in accepted:
        number(value)
    precision, tolerance = question.get("precision"), question.get("tolerance")
    if precision is not None and (type(precision) is not int or not 0 <= precision <= 12 or tolerance is not None):
        raise ValueError("Use either a precision from 0 to 12 or an absolute tolerance")
    if tolerance is not None and number(tolerance) < 0:
        raise ValueError("An answer tolerance must be non-negative")
    return {"kind": "numeric", "accepted": accepted, "precision": precision, "tolerance": tolerance}


def answer_sheet(series, year, paper, solutions, paper_digest, target, cache, data):
    if series == "cemc-bcc-grade-5-6" and year in BEAVER_KEYS:
        key = BEAVER_KEYS[year]
        if paper_digest != key["problemsSHA256"] or not solutions.is_file() or digest(solutions) != key["solutionsSHA256"]:
            raise ValueError(f"The checked booklet or solution key has changed: {paper.parent}")
        questions = beaver_questions(paper, target, key["questionPages"], paper_digest, cache)
        return {"choices": list("ABCD"), "questions": questions, "answerKey": list(key["answers"])}

    metadata = paper.with_name("contest.json")
    if data is not None:
        if paper.is_file() and data.get("source", {}).get("sha256") != paper_digest:
            raise ValueError(f"The question metadata does not match {paper}")
        questions = data["questions"]
        if not (1 <= len(questions) <= 200) or [q["number"] for q in questions] != list(range(1, len(questions) + 1)):
            raise ValueError(f"Inconsistent answer sheet in {metadata}")
        native_questions = []
        options = None
        key = []
        for question in questions:
            artwork = question.get("artwork")
            choices = []
            for option in question.get("choices", []):
                choice = {"id": option["id"], "text": option.get("text")}
                if option.get("image"):
                    choice["figure"] = copy_figure(paper.parent, target, option["image"], f"Illustration for choice {option['id']}")
                if not (choice.get("text") or choice.get("figure") or artwork):
                    raise ValueError(f"Missing choice content in {metadata}, question {question['number']}")
                choices.append(choice)
            figures = [copy_figure(paper.parent, target, figure["file"], figure.get("alt") or "Question illustration")
                       for figure in question.get("figures", [])]
            if not question["statement"].strip():
                raise ValueError(f"Missing question statement in {metadata}, question {question['number']}")
            native = {"figures": figures, "choices": choices}
            if artwork:
                # The artwork already shows the problem text and printed choices.
                native["artwork"] = copy_figure(paper.parent, target, artwork["file"],
                                                artwork.get("alt") or question["statement"])
            else:
                native["statement"] = question["statement"]
            if question.get("type") == "numeric":
                native["numericRule"] = numeric_rule(question)
                key.append("")
            else:
                choice_ids = [choice["id"] for choice in choices]
                if (not 2 <= len(choice_ids) <= 12 or len(set(choice_ids)) != len(choice_ids)
                        or any(not choice.strip() for choice in choice_ids) or options not in (None, choice_ids)):
                    raise ValueError(f"Inconsistent choices in {metadata}, question {question['number']}")
                options = choice_ids
                key.append(question.get("correct_choice"))
            native_questions.append(native)
        bundle = {"choices": options or [], "questions": native_questions}
        if options and all(answer is not None for answer in key):
            bundle["answerKey"] = key
        if series == "math-kangaroo-usa-grade-5-6" and year == "2025":
            if paper_digest != KANGAROO_KEY["problemsSHA256"]:
                raise ValueError(f"The checked Math Kangaroo booklet changed: {paper}")
            bundle["answerKey"] = list(KANGAROO_KEY["answers"])
        return bundle
    raise ValueError(f"No individual question content is available for {paper}")


def stage(source, destination, cache):
    contests = []
    known_ids = set()
    folders = {p.parent for name in ("problems.pdf", "contest.json") for p in source.rglob(name)}
    destination.mkdir(parents=True)
    for folder in sorted(folders):
        paper = folder / "problems.pdf"
        series = folder.parent
        if not re.fullmatch(r"[0-9]{4}", folder.name):
            raise ValueError(f"Expected a four-digit contest year in {folder}")
        contest_id = re.sub(r"[^a-z0-9]+", "-", f"{series.name}-{folder.name}".lower()).strip("-")
        if contest_id in known_ids:
            raise ValueError(f"Duplicate contest ID: {contest_id}")
        known_ids.add(contest_id)
        metadata = folder / "contest.json"
        data = json.loads(metadata.read_text(encoding="utf-8")) if metadata.is_file() else None
        title, subject, grades = SERIES.get(series.name, (series.name.replace("-", " ").title(), "Other", "Unspecified"))
        if data:
            title = data.get("series_title") or title
            subject = data.get("subject") or subject
            if data.get("grades"):
                grades = "–".join(map(str, data["grades"]))
        target = destination / contest_id
        target.mkdir()
        solutions = folder / "solutions.pdf"
        if paper.is_file():
            check_pdf(paper)
        paper_digest = digest(paper if paper.is_file() else metadata)
        sheet = answer_sheet(series.name, folder.name, paper, solutions, paper_digest, target, cache, data)
        if "answerKey" in sheet and (len(sheet["answerKey"]) != len(sheet["questions"])
                                     or any(answer != "" if "numericRule" in question else answer not in sheet["choices"]
                                            for question, answer in zip(sheet["questions"], sheet["answerKey"]))):
            raise ValueError(f"Invalid answer key for {paper}")
        revision = paper_digest
        if paper.is_file() and any("numericRule" in question for question in sheet["questions"]):
            metadata_digest = digest(metadata)
            revision = hashlib.sha256(f"{paper_digest}:{metadata_digest}".encode()).hexdigest()
        contests.append({
            "id": contest_id, "title": title, "subject": subject, "year": int(folder.name),
            "grades": grades, "documentDigest": revision, **sheet,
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
