from __future__ import annotations

import html
import re

MATCH_ANY_KEYWORD = "anyKeyword"
MATCH_FULL_SENTENCE = "fullSentence"


def normalize_match_mode(value: str | None) -> str:
    raw = (value or "").strip()
    if raw in {MATCH_FULL_SENTENCE, "phrase", "sentence", "full_sentence", "full-sentence"}:
        return MATCH_FULL_SENTENCE
    return MATCH_ANY_KEYWORD


def folded_text(text: str) -> str:
    return re.sub(r"\s+", " ", re.sub(r"[^a-z0-9\s]+", " ", (text or "").lower())).strip()


def ebay_search_query(query: str, match_mode: str | None) -> str:
    q = (query or "").strip()
    if normalize_match_mode(match_mode) != MATCH_FULL_SENTENCE:
        return q
    inner = q.strip('"').strip()
    return f'"{inner}"'


def title_matches_query(title: str, query: str, match_mode: str | None) -> bool:
    mode = normalize_match_mode(match_mode)
    needle = folded_text(query)
    hay = folded_text(title)
    if not needle:
        return True
    if mode == MATCH_FULL_SENTENCE:
        return needle in hay
    words = [word for word in needle.split() if len(word) > 1]
    if not words:
        return needle in hay
    return any(word in hay for word in words)


def join_words(words: list[str]) -> str:
    """Store words or phrases as comma-separated text, without repeats."""
    unique: dict[str, str] = {}
    for entry in words:
        for word in entry.split(","):
            word = " ".join(word.split())
            if folded_text(word):
                unique.setdefault(folded_text(word), word)
    return ",".join(unique.values())


def split_words(text: str | None) -> list[str]:
    return [word for word in (text or "").split(",") if word]


def title_has_excluded(title: str, words: list[str]) -> bool:
    """Whole words only, so "part" skips "Parts" but not "Apartment"."""
    hay = folded_text(html.unescape(title or ""))
    for word in words:
        needle = folded_text(word)
        if needle and re.search(rf"\b{re.escape(needle)}(?:s|es)?\b", hay):
            return True
    return False
