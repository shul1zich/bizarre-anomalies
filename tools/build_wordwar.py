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
    if "ADVB" in g:
        return "adverb"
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
    "я ты он она оно мы вы они кто что этот тот такой мой твой наш ваш свой себя сам самый каждый всякий весь иной другой никто ничто никакой ничей некий некто нечто некоторый который какой чей сколько таков каков".split()
)
# Prefer attested short words to isolated letter names, measures and particles.
short = set(
    "ад аз ар ас го еж ил ля ми ню ом ор па пи ре уд уж ум ус юг яд як ям яр".split()
)
# Disallow lexical accidents, marginal entries and geographic homonyms.
omit = set(
    "шкало хорх больший новое злое разное жк нии рф ссср сша оон вуз мвд госдума ржд гаи мкад сми снт ртс егэ нло пво оао исп аэс хз сынов аббр днк рнк жкх тсж мчс тнт вдв мгу фсб ммм мрт гибдд ндс цру нато тасс".split()
)
# Curate personal names separately. OpenCorpora's Name category alone
# would admit thousands of international names and geographic homonyms.
names = set("""
аарон август авдей авдотья аврора агата агафья аглая агнесса агния адам азамат азат аида
айдар айрат аксинья алан алевтина александр александра алексей алена алик алина алиса
алла альберт альбина анастасия анатолий ангелина андрей андрюха андрюша анжела анжелика
анна антон антонина антоша анфиса анюта аня арина аркадий арсен арсений артем артемий
артемка артур архип ася ахмат ахмед ашот богдан богдана борис борислав борька боря
бронислав вадик вадим валентин валентина валера валерий валерия валя ванька ванюша ваня
варвара варя васек василий василиса васька вася вениамин веня вера вероника вика виктор
виктория вилена виталий виталик виталина витька витя влад владик владимир владислав
владислава вова вовка володя всеволод вячеслав гавриил галина галя гена геннадий георгий
герман глеб гоша григор григорий гриша давид даниил данил данила даниэль даня дарина
дарья даша дашка демид денис дениска деня диана дима димка дина динар дмитрий добрыня
ева евгений евгения евдокия егор егорка екатерина елена елизавета елисей ефим жан жанна
женька женя жора захар зина зинаида злата зоя ибрагим иван игорь изабелла ильгиз ильдар
илья ильяс илюша инга инна иннокентий иосиф ира ирина иришка исаак искандер ислам
камилла карина каролина катька катюша катя кира кирилл клава клавдия клим колька коля
колян константин костик костя кристина кристя ксения ксюха ксюша кузьма кузя лада лара
лариса лев лева лена леня леон леонид леонтий лера леха леша лида лидия лиза лилия лиля
лина лука лукьян люба любовь люда людмила майя макар макс максик максим марат маргарита
марина мария марк марта марья марьяна матвей маша машка милана милена мирон мирослав
мирослава митя михаил миша мишаня мишка моисей мурат муслим мухаммед надежда надя назар
настюша настя наталия наталья наташа нелли ника никита никитка николай нина нонна оксана
олег олеся ольга олька оля оскар павел паша пашка петр петька петя платон полина поля
прохор раиса рамазан рамиль ратмир рафаэль регина ренат ринат рита роза рома роман ромка
ромочка ростислав руслан руслана рустам савва савелий санька саня саша сашка света
светлана святослав сема семен сеня серафим серафима сергей серега сережа слава снежана
соня софия софья станислав стас степа степан таисия тамара танюша таня татьяна тая тема
тима тимофей тимур тихон тоня тоша ульяна уля федор федот федя филипп фома шура шурик
эдуард элина эльвира эльмира эмиль эрик юлиан юлия юля юра юрий юрка яков ян яна ярослав
ярослава яша
""".split())
slots = {
    "pronoun": pronouns, "noun": set(), "verb": set(), "adj": set(),
    "adverb": set(), "name": names,
}


def eligible(c, w, score, head):
    if w in omit or (len(w) == 2 and w not in short):
        return False
    if len(w) > 20 and score < 500:
        return False
    if c == "adverb":
        return head >= 36
    if c == "adj":
        if not w.endswith(("ый", "ой", "ий")):
            return False
        if w.endswith(("ский", "цкий")) and score < 750:
            return False
        if w.endswith(("ейший", "айший", "ийший")):
            return False
        return score >= 48 and head >= 7
    if c == "verb":
        return score >= 24 and head >= 4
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
        and score < 65
    ):
        return False
    return score >= 29 and head >= 6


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
