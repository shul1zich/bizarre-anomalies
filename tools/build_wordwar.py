"""Offline export only. See bizarre_anomalies/WORD_WAR.md for data credits.
Use wordfreq==3.1.1 pymorphy3==2.0.6 pymorphy3-dicts-ru==2.4.417150.4580142.
The exported list is a CC BY-SA 4.0 adaptation. Does not modify local overrides.
"""

from pathlib import Path
import re, collections, pymorphy3, wordfreq

d = pymorphy3.MorphAnalyzer().dictionary
freq = wordfreq.get_frequency_dict("ru")
bad = set(
    "Name Surn Patr Geox Orgn Abbr Init Erro Dist Arch Pltm Supr Apro Anum Litr".split()
)


def kind(t):
    g = t.grammemes
    if bad & g:
        return None
    if {"NOUN", "sing", "nomn"} <= g:
        return "noun"
    if "INFN" in g:
        return "verb"
    if {"ADJF", "sing", "masc", "nomn"} <= g:
        return "adj"


paradigm = [kind(d.build_tag_info(i, 0)) for i in range(len(d.paradigms))]


def norm(x):
    return x.replace("ё", "е")


weights = collections.defaultdict(float)
last = None
for word, (p, i) in d.words.iteritems():
    if word != last:
        last, visited = word, set()
    cat = paradigm[p]
    if not cat:
        continue
    f = freq.get(word, 0) or freq.get(norm(word), 0)
    if not f:
        continue
    lemma = d.build_normal_form(p, i, word)
    if not re.fullmatch("[а-яё]{2,32}", lemma):
        continue
    g = d.build_tag_info(p, i).grammemes
    # E.g. счастье may be a full nominative variant of счастие. Use the
    # frequent modern spelling, even if it isn't first in the paradigm.
    if word != lemma and kind(d.build_tag_info(p, i)) == cat:
        lemma = word
    if g & bad or "COMP" in g or "PRTF" in g:
        continue
    # Count the surface form only once per headword.
    k = (cat, norm(lemma))
    if k in visited:
        continue
    visited.add(k)
    weights[k] += f


def ranking():
    for (cat, w), f in weights.items():
        h = freq.get(w, 0)
        yield ((f + h * 2) * 1e9, cat, w, f * 1e9, h * 1e9)


pronouns = set(
    "я ты он она оно мы вы они кто что этот тот такой мой твой наш ваш свой себя".split()
)
# Prefer attested short words to isolated letter names, measures and particles.
short = set(
    "ад аз ар ас го еж ил ля ми ню ом ор па пи ре уд уж ум ус юг яд як ям яр".split()
)
# Disallow lexical accidents, marginal entries and geographic homonyms.
omit = set(
    "шкало хорх юра больший тут весь новое злое разное жк нии рф ссср сша оон вуз мвд госдума ржд гаи мкад сми снт ртс егэ нло пво оао исп аэс хз сынов аббр днк рнк жкх тсж мчс тнт вдв мгу фсб ммм мрт гибдд ндс цру нато тасс".split()
)
slots = {"pronoun": pronouns, "noun": set(), "verb": set(), "adj": set()}


def eligible(c, w, score, head):
    if w in omit or (len(w) == 2 and w not in short):
        return False
    if len(w) > 20 and score < 500:
        return False
    if c == "adj":
        if not w.endswith(("ый", "ой", "ий")):
            return False
        if w.endswith(("ский", "цкий")) and score < 900:
            return False
        if w.endswith(("ейший", "айший", "ийший")):
            return False
        return score >= 100 and head >= 14
    if c == "verb":
        return score >= 63 and head >= 10
    if (
        w.endswith(
            (
                "ирование",
                "метрия",
                "логия",
                "аза",
                "лизм",
                "истость",
                "оид",
                "генез",
                "терапия",
                "филия",
                "итис",
            )
        )
        and score < 480
    ):
        return False
    return score >= 75 and head >= 15


for score, cat, w, _, head in ranking():
    if eligible(cat, w, round(score), round(head)):
        slots[cat].add(w)
seen = set()
out = ["--[[", "WORD WAR / OpenCorpora + wordfreq / CC BY-SA 4.0 / see WORD_WAR.md"]
for category, words in slots.items():
    keep = words - seen
    seen.update(keep)
    print(category, len(keep))
    out.extend(["#" + category, *sorted(keep)])
out.append("]]")
print("total", len(seen))
target = (
    Path(__file__).resolve().parents[1]
    / "bizarre_anomalies/lua/bizarre/locale/wordwar_ru.lua"
)
target.write_text("\n".join(out) + "\n", encoding="utf-8")
