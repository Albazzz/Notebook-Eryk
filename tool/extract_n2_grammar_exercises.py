#!/usr/bin/env python3
"""Bài tập cho từng mẫu ngữ pháp của khoá "Tiếng Nhật N2" (textbook 5 trong seed J-LAS).

Nguồn bài tập: lộ trình JPath N2 của J-LAS (data/sources/jlas_n2/learning_data_N2.sql, bảng jpath_grammar và
jpath_grammar_question; câu hỏi do J-LAS soạn, trạng thái AI_CHECKED, có giải thích tiếng Việt). Mỗi mẫu của giáo
trình được gắn với ĐÚNG MỘT mẫu JPath:
  1. trùng nguyên văn pattern (bỏ dấu cách, 〜/～/~, chuẩn hoá NFKC), hoặc trùng một biến thể trong pattern_variants_json;
  2. nếu không: trùng "lõi" tiếng Nhật (chuỗi kana/Kanji dài nhất của mỗi biến thể, ví dụ に関して / に関する);
     hoà điểm thì chọn mẫu có nhiều câu hỏi hơn, rồi pattern ngắn hơn.
Mẫu nào không gắn được thì ghi "jpathCode": null và "questions": [] (không đoán).

Chạy:  python tool/extract_n2_grammar_exercises.py
Ra:    data/sources/jlas_n2/grammar_exercises.json  (tất định: chạy lại ra giống hệt từng byte)
       in bảng ghép ra màn hình để người xem kiểm tra.
"""
from __future__ import annotations

import json
import re
import sys
import unicodedata
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "data/sources/jlas_n2"
SEED = SRC / "seed_data_jlas.sql"
PATH_DATA = SRC / "learning_data_N2.sql"
OUT = SRC / "grammar_exercises.json"
TEXTBOOK_ID = "5"
JAPANESE = re.compile(r"[぀-ヿ㐀-鿿々ー]+")
STOP_CORES = {"ます", "ない"}  # pieces of "thể ます", "V-ない": slots, not the grammar itself


def tuples(block: str) -> list[list]:
    """Rows of a MySQL VALUES list: strings ('…' with '' and backslash escapes), numbers and NULL."""
    out, row, i, n = [], None, 0, len(block)
    while i < n:
        c = block[i]
        if row is None:
            if c == "(":
                row = []
            i += 1
            continue
        if c == "'":
            j, buf = i + 1, []
            while j < n:
                ch = block[j]
                if ch == "\\" and j + 1 < n:
                    buf.append({"n": "\n", "t": "\t", "0": "\0", "r": "\r"}.get(block[j + 1], block[j + 1]))
                    j += 2
                elif ch == "'" and j + 1 < n and block[j + 1] == "'":
                    buf.append("'")
                    j += 2
                elif ch == "'":
                    break
                else:
                    buf.append(ch)
                    j += 1
            row.append("".join(buf))
            i = j + 1
        elif c == ")":
            out.append(row)
            row = None
            i += 1
        elif c in ", \n\r\t":
            i += 1
        else:
            m = re.match(r"NULL|-?\d+(?:\.\d+)?", block[i:])
            if not m:
                raise ValueError(f"unexpected {block[i:i + 40]!r}")
            row.append(None if m.group(0) == "NULL" else m.group(0))
            i += len(m.group(0))
    return out


def table(text: str, name: str) -> list[dict]:
    rows = []
    for m in re.finditer(r"INSERT INTO `?" + name + r"`? \(([^)]*)\) VALUES(.*?);\s*\n", text, re.S):
        cols = [c.strip(" `") for c in m.group(1).split(",")]
        for r in tuples(m.group(2)):
            if len(r) != len(cols):
                raise ValueError(f"{name}: {len(r)} values for {len(cols)} columns")
            rows.append(dict(zip(cols, r)))
    return rows


def norm(pattern: str) -> str:
    text = unicodedata.normalize("NFKC", pattern or "")
    return re.sub(r"[\s〜~～]", "", text)


def cores(pattern: str) -> set[str]:
    found = set()
    text = re.sub(r"thể\s*\S+|\(bỏ[^)]*\)|（[^）]*）|\([^)]*\)|<[^>]*>", " ", unicodedata.normalize("NFKC", pattern or ""))
    for variant in re.split(r"[/／・、,]", text):
        pieces = [p for p in JAPANESE.findall(variant) if len(p) >= 2 and p not in STOP_CORES]
        if pieces:
            found.add(max(pieces, key=len))
    return found


def variants(g: dict) -> list[str]:
    out = [g["pattern"] or "", g["family_key"] or ""]
    try:
        out += [v for v in json.loads(g["pattern_variants_json"] or "[]") if isinstance(v, str)]
    except json.JSONDecodeError:
        pass
    return out


def pick(point: dict, grammars: list[dict], counts: dict[str, int]) -> tuple[dict | None, str]:
    exact = norm(point["pattern"])
    hits = [g for g in grammars if exact in {norm(v) for v in variants(g)}]
    how = "nguyên văn"
    if not hits:
        want = cores(point["pattern"])
        scored = []
        # Prefer patterns that actually have questions; fall back to the rest only when none of those match.
        with_questions = [g for g in grammars if counts.get(g["code"], 0)]
        for g in with_questions:
            have = set().union(*(cores(v) for v in variants(g)))
            same = len(want & have)
            if same:
                scored.append((same, g))
        if not scored:
            for g in grammars:
                have = set().union(*(cores(v) for v in variants(g)))
                same = len(want & have)
                if same:
                    scored.append((same, g))
        if scored:
            best = max(s for s, _ in scored)
            hits = [g for s, g in scored if s == best]
            how = "lõi"
    if not hits:
        return None, "không khớp"
    hits.sort(key=lambda g: (-counts.get(g["code"], 0), len(g["pattern"] or ""), g["code"]))
    return hits[0], how


def question(q: dict) -> dict:
    def load(value):
        return json.loads(value) if value else None
    return {
        "code": q["code"],
        "type": q["question_type"],          # FILL, MEANING, ERROR, ORDER_STAR, FILL_TEXT, ORDER
        "bank": q["bank"],
        "prompt": q["prompt_ja"] or "",
        "promptFurigana": q["prompt_furigana"] or "",
        "options": load(q["options_json"]) or [],
        "answerIndex": int(q["answer_index"]) if q["answer_index"] is not None else None,
        "pieces": load(q["pieces_json"]) or [],
        "answerOrder": load(q["answer_order_json"]) or [],
        "answerText": q["answer_text"] or "",
        "accept": load(q["accept_json"]) or [],
        "explanation": q["explanation_vi"] or "",
    }


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8")
    seed = SEED.read_text(encoding="utf-8")
    units = {r["id"] for r in table(seed, "unit") if r["textbook_id"] == TEXTBOOK_ID}
    lessons = {r["id"] for r in table(seed, "lesson") if r["unit_id"] in units}
    points = sorted((r for r in table(seed, "grammar_point") if r["lesson_id"] in lessons),
                    key=lambda r: (int(r["lesson_id"]), int(r["order_index"] or 0), int(r["id"])))
    path = PATH_DATA.read_text(encoding="utf-8")
    grammars = [g for g in table(path, "jpath_grammar") if g["level"] == "N2"]
    questions = defaultdict(list)
    for q in table(path, "jpath_grammar_question"):
        questions[q["grammar_code"]].append(q)
    for items in questions.values():
        items.sort(key=lambda q: (int(q["sort_order"] or 0), q["code"]))
    counts = {code: len(items) for code, items in questions.items()}

    result, missing = {}, []
    for p in points:
        g, how = pick(p, grammars, counts)
        result[p["id"]] = {
            "lessonId": int(p["lesson_id"]),
            "pattern": p["pattern"],
            "jpathCode": g["code"] if g else None,
            "jpathPattern": g["pattern"] if g else None,
            "match": how,
            "questions": [question(q) for q in questions.get(g["code"], [])] if g else [],
        }
        print(f'{p["pattern"]:<40} -> {g["pattern"] if g else "—":<32} [{how}] {len(result[p["id"]]["questions"])} câu')
        if not result[p["id"]]["questions"]:
            missing.append(p["pattern"])
    OUT.write_text(json.dumps(result, ensure_ascii=False, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    total = sum(len(v["questions"]) for v in result.values())
    print(f"\n{len(points)} mẫu, {len(points) - len(missing)} mẫu có bài tập, tổng {total} câu. Không có bài tập: {missing}")


if __name__ == "__main__":
    main()
