#!/usr/bin/env python3
"""Build the bundled NoteEryk N2 course from the checked J-LAS sources."""

from collections import defaultdict
import json
from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "data/sources/jlas_n2"
OUTPUT = ROOT / "assets/courses/jlas_n2.json"
KANJI = re.compile(r"[\u3400-\u4dbf\u4e00-\u9fff々]")
COLUMNS = {
    "textbook": "id title description jlpt_level status",
    "unit": "id textbook_id title description order_index",
    "lesson": "id unit_id knowledge_tag_id title description order_index estimated_minutes lesson_type skill situation_tag is_review status",
    "lesson_section": "id lesson_id title section_type order_index",
    "content_item": "id section_id content_type grammar_point_id title content translated_text order_index",
    "content_vocabulary": "content_item_id vocabulary_id",
    "vocabulary_entry": "id expression normalized_expression reading normalized_reading meaning word_type jlpt_level example_ja example_vi usage_scope dictionary_status",
    "grammar_point": "id lesson_id tag_id pattern meaning example note order_index",
    "dialogue_role": "id lesson_id code name_vi name_ja description voice_code",
    "dialogue_line_detail": "content_item_id dialogue_role_id scene_code bubble_side bubble_x bubble_y",
    "dialogue_line_chunk": "id content_item_id order_index surface meaning_vi",
}
INSERT = re.compile(r"^INSERT INTO `(\w+)` \(([^\n]+)\) VALUES|^INSERT INTO (\w+) \(([^\n]+)\) VALUES", re.M)
LITERAL = re.compile(r"NULL|-?\d+(?:\.\d+)?")
ESCAPES = {"0": "\0", "n": "\n", "r": "\r", "t": "\t", "b": "\b", "Z": "\x1a"}
OPTIONAL_VOCAB_COLUMNS = {"word_type", "example_ja", "example_vi"}
VOCAB_UPDATE = "ON DUPLICATE KEY UPDATE id = id;"


def read_values(sql, start, *, allow_vocab_update=False):
    index = start
    row = None
    while index < len(sql):
        char = sql[index]
        index += 1
        if char.isspace() or char == ",":
            continue
        if row is None:
            if char == ";":
                return
            if allow_vocab_update and sql.startswith(VOCAB_UPDATE, index - 1):
                return
            if char != "(":
                raise ValueError(f"Expected tuple at offset {index - 1}")
            row = []
        elif char == ")":
            yield row
            row = None
        elif char == "'":
            chars = []
            while index < len(sql):
                char = sql[index]
                index += 1
                if char == "\\" and index < len(sql):
                    escaped = sql[index]
                    chars.append(ESCAPES.get(escaped, escaped))
                    index += 1
                elif char == "'" and sql[index:index + 1] == "'":
                    chars.append("'")
                    index += 1
                elif char == "'":
                    break
                else:
                    chars.append(char)
            else:
                raise ValueError("Unterminated SQL string")
            row.append("".join(chars).strip())
        else:
            value = LITERAL.match(sql, index - 1)
            if value is None:
                raise ValueError(f"Unexpected SQL value at offset {index - 1}")
            token = value.group()
            row.append(None if token == "NULL" else float(token) if "." in token else int(token))
            index = value.end()
    raise ValueError("Unterminated INSERT block")


def read_tables(sql):
    tables = defaultdict(list)
    for header in INSERT.finditer(sql):
        name = header.group(1) or header.group(3)
        if name not in COLUMNS:
            continue
        expected = COLUMNS[name].split()
        actual = [column.strip(" `") for column in (header.group(2) or header.group(4)).split(",")]
        short_vocabulary = name == "vocabulary_entry" and actual == [
            column for column in expected if column not in OPTIONAL_VOCAB_COLUMNS
        ]
        if actual != expected and not short_vocabulary:
            raise ValueError(f"{name}: expected columns {expected}, got {actual}")
        for values in read_values(sql, header.end(), allow_vocab_update=short_vocabulary):
            tables[name].append(dict(zip(actual, values, strict=True)))
    if missing := COLUMNS.keys() - tables.keys():
        raise ValueError(f"Missing tables: {', '.join(sorted(missing))}")
    return tables


def group(rows, field):
    result = defaultdict(list)
    for row in rows:
        result[row[field]].append(row)
    return result


def ordered(rows):
    return sorted(rows, key=lambda row: row["order_index"])


def value(row, key):
    return row.get(key) or ""


def course_han_viet(word, readings):
    reading = readings.get(word, "").strip()
    if reading == "-" or (not KANJI.search(word) and len(reading.split()) < 2):
        return ""
    return reading


def export_word(row, readings):
    word = value(row, "expression")
    return {
        "word": word,
        "reading": value(row, "reading"),
        "hanViet": course_han_viet(word, readings),
        "meaning": value(row, "meaning"),
        "type": value(row, "word_type"),
        "exampleJa": value(row, "example_ja"),
        "exampleVi": value(row, "example_vi"),
    }


def export_grammar(row, exercises):
    japanese, _, vietnamese = value(row, "example").partition("\n")
    return {
        "id": row["id"],
        "pattern": value(row, "pattern"),
        "meaning": value(row, "meaning"),
        "exampleJa": japanese.strip(),
        "exampleVi": vietnamese.strip(),
        "note": value(row, "note"),
        "exercises": exercises.get(str(row["id"]), {}).get("questions", []),
    }


def export_dialogue(roles, lines, details, chunks):
    if not roles:
        return None
    role_codes = {role["id"]: value(role, "code") for role in roles}
    return {
        "roles": [
            {"code": value(role, "code"), "nameVi": value(role, "name_vi"),
             "nameJa": value(role, "name_ja"), "description": value(role, "description")}
            for role in roles
        ],
        "lines": [
            {"role": role_codes[details[line["id"]]["dialogue_role_id"]],
             "ja": value(line, "content"), "vi": value(line, "translated_text"),
             "chunks": [
                 {"surface": value(part, "surface"), "meaning": value(part, "meaning_vi")}
                 for part in ordered(chunks[line["id"]])
             ]}
            for line in lines
        ],
    }


def build_course(tables, readings, exercises):
    textbook = next(row for row in tables["textbook"] if row["id"] == 5)
    if (textbook["title"], textbook["jlpt_level"]) != ("Tiếng Nhật N2", "N2"):
        raise ValueError(f"Unexpected textbook 5: {textbook['title']}, {textbook['jlpt_level']}")
    course = {"id": "jlas_n2", "title": textbook["title"], "level": textbook["jlpt_level"], "units": []}
    by_unit = group(tables["lesson"], "unit_id")
    sections = {row["id"]: row["lesson_id"] for row in tables["lesson_section"]}
    items = defaultdict(list)
    for item in tables["content_item"]:
        items[sections[item["section_id"]]].append(item)
    links = group(tables["content_vocabulary"], "content_item_id")
    vocab = {row["id"]: row for row in tables["vocabulary_entry"]}
    grammar = group(tables["grammar_point"], "lesson_id")
    roles = group(tables["dialogue_role"], "lesson_id")
    details = {row["content_item_id"]: row for row in tables["dialogue_line_detail"]}
    chunks = group(tables["dialogue_line_chunk"], "content_item_id")
    link_counts = {}
    lesson_number = 0
    for unit in ordered(group(tables["unit"], "textbook_id")[5]):
        lessons = []
        course["units"].append({"id": unit["id"], "title": value(unit, "title"), "lessons": lessons})
        for lesson in ordered(by_unit[unit["id"]]):
            lesson_id = lesson["id"]
            lesson_number += 1
            content = ordered(items[lesson_id])
            words = {}
            lesson_links = 0
            for item in content:
                for link in links[item["id"]]:
                    lesson_links += 1
                    word = export_word(vocab[link["vocabulary_id"]], readings)
                    words.setdefault((word["word"], word["reading"]), word)
            link_counts[lesson_id] = lesson_links
            lessons.append({
                "id": lesson_id, "number": lesson_number, "title": value(lesson, "title"),
                "words": list(words.values()),
                "grammar": [export_grammar(row, exercises) for row in ordered(grammar[lesson_id])],
                "dialogue": export_dialogue(roles[lesson_id], [item for item in content if item["id"] in details], details, chunks),
            })
    return course, link_counts


def validate(course, link_counts):
    lessons = [lesson for unit in course["units"] for lesson in unit["lessons"]]
    words = {(word["word"], word["reading"]): word for lesson in lessons for word in lesson["words"]}
    grammar = [row for lesson in lessons for row in lesson["grammar"]]
    dialogues = [lesson["dialogue"] for lesson in lessons if lesson["dialogue"] is not None]
    checks = [
        ("Units", len(course["units"]), 6),
        ("Lessons", len(lessons), 30),
        ("Vocabulary links", sum(link_counts.values()), 2037),
        ("Unique words", len(words), 2037),
        ("Grammar patterns", len(grammar), 137),
        ("Lessons with dialogue", len(dialogues), 16),
        ("Dialogue roles", sum(len(dialogue["roles"]) for dialogue in dialogues), 34),
        ("Kanji words without Han Viet", sum(bool(KANJI.search(word["word"])) and not word["hanViet"] for word in words.values()), 0),
        ("Grammar patterns with exercises", sum(bool(row["exercises"]) for row in grammar), 136),
        ("Exercise questions", sum(len(row["exercises"]) for row in grammar), 2040),
    ]
    valid = True
    for label, actual, expected in checks:
        print(f"{label}: {actual}" + (f" (expected {expected})" if actual != expected else ""))
        valid &= actual == expected
    for lesson in lessons:
        actual = link_counts[lesson["id"]]
        expected = 67 if lesson["number"] >= 28 else 68
        if actual != expected:
            print(f"Lesson {lesson['number']} (id {lesson['id']}): {actual} vocabulary links (expected {expected})")
            valid = False
    if valid:
        print("Vocabulary links per lesson: 27 x 68 + 3 x 67")
    return valid


def main():
    tables = read_tables((SOURCE / "seed_data_jlas.sql").read_text(encoding="utf-8"))
    readings = json.loads((SOURCE / "jlas_textbook_han_viet.json").read_text(encoding="utf-8"))
    exercises = json.loads((SOURCE / "grammar_exercises.json").read_text(encoding="utf-8"))
    course, link_counts = build_course(tables, readings, exercises)
    if not validate(course, link_counts):
        return 1
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_bytes((json.dumps(course, ensure_ascii=False, indent=1, sort_keys=True) + "\n").encode("utf-8"))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, StopIteration) as error:
        sys.exit(f"Cannot build N2 course: {error}")
