from __future__ import annotations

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
