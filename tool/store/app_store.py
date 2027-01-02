"""Writes docs/store/app_store_listing.json, the App Store texts of every language.

    python tool/store/app_store.py

Name, subtitle and the hidden keyword field are Apple's own and live here; words
come from docs/store/KEYWORDS.md. The rest is reused, already translated text:
the description from play_listing.json, What's New from the release notes and the
Plus trial line from the app. Apple searches the name, subtitle and keywords
together and never the description, so no word is repeated across those three.

Limits: name 30, subtitle 30, keywords 100, promotional text 170, others 4000.
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STORE = ROOT / "docs" / "store"
SITE = "https://legal.pranta.dev/jadewell"
# Release notes lines that are only true on Android, by version (counted from 0).
ANDROID_ONLY = {"2.1.0": {3}}  # the refresh rate setting
# Versions that never went live on the App Store: their news joins the next one's.
# Both end in a "small fixes" line, so the older one drops its own.
SKIPPED = {"2.2.0": ["2.1.0"]}
LATIN = "Mahjong Solitaire: Jadewell"

# App Store locale: (Play locale, app language, name, subtitle, keywords)
TEXTS = {
    "en-US": ("en-US", "en", LATIN, "Classic Tile Match, Offline",
              "majong,majhong,free,games,seniors,puzzle,big,tiles,zen,koi,garden,relaxing,pairs,board,daily,brain"),
    "es-MX": ("es-419", "es", LATIN, "Solitario clásico sin internet",
              "majong,gratis,juegos,fichas,grandes,adultos,mayores,zen,koi,jardín,rompecabezas,relajante,parejas"),
    "es-ES": ("es-ES", "es", LATIN, "Solitario clásico sin internet",
              "majong,gratis,juegos,fichas,grandes,adultos,mayores,zen,koi,jardín,rompecabezas,relajante,parejas"),
    "pt-BR": ("pt-BR", "pt", LATIN, "Paciência clássica offline",
              "majong,gratis,jogos,peças,grandes,idosos,zen,koi,carpas,jardim,quebra-cabeça,relaxante,pares,diário"),
    "de-DE": ("de-DE", "de", LATIN, "Klassisches Solitär, offline",
              "majong,kostenlos,spiele,steine,große,senioren,zen,koi,garten,puzzle,rätsel,entspannung,paare,täglich"),
    "fr-FR": ("fr-FR", "fr", LATIN, "Tuiles classiques, hors ligne",
              "majong,gratuit,jeu,jeux,senior,adulte,grandes,zen,koi,jardin,puzzle,réflexion,relaxant,paires"),
    "it": ("it-IT", "it", LATIN, "Solitario classico offline",
           "majong,gratis,giochi,classic,tessere,grandi,anziani,zen,koi,giardino,puzzle,rompicapo,rilassante"),
    "id": ("id", "id", LATIN, "Game Cocok Ubin, Offline",
           "majong,gratis,klasik,puzzle,santai,zen,koi,taman,pasangan,teka,teki,harian,otak,tenang,besar,susun"),
    "pl": ("pl-PL", "pl", LATIN, "Klasyczny pasjans offline",
           "majong,madżong,classic,darmowe,gry,kafelki,duże,seniorów,zen,koi,ogród,logiczna,relaks,pary"),
    "tr": ("tr-TR", "tr", LATIN, "Klasik Taş Eşleştirme Oyunu",
           "majong,ücretsiz,internetsiz,offline,bulmaca,zen,koi,bahçe,rahatlatıcı,çift,günlük,zeka,büyük,sakin"),
    "ru": ("ru-RU", "ru", "Маджонг пасьянс: Jadewell", "Классический, без интернета",
           "mahjong,solitaire,бесплатно,игры,головоломка,плитки,крупные,дзен,кои,сад,пары,логика,отдых,сложный"),
    "ar-SA": ("ar", "ar", "ما جونغ سوليتير: Jadewell", "لعبة ألغاز كلاسيكية بدون نت",
              "ماجونغ,ماهجونغ,mahjong,solitaire,مجانية,أحجار,كبيرة,أزواج,استرخاء,هادئة,كوي,حديقة,يومية,ذكاء,صينية"),
    "hi": ("hi-IN", "hi", LATIN, "ऑफ़लाइन क्लासिक टाइल गेम",
           "माहजोंग,majong,free,offline,game,classic,tile,match,puzzle,zen,koi,garden,relax,पहेली,मुफ़्त,दिमाग"),
    "bn-BD": ("bn-BD", "bn", LATIN, "অফলাইন ক্লাসিক টাইল গেম",
              "মাহজং,majong,free,offline,game,classic,tile,match,puzzle,zen,koi,garden,relax,ধাঁধা,ফ্রি,মাথা"),
    "ja": ("ja-JP", "ja", "麻雀ソリティアパズル: Jadewell", "オフラインで遊べる牌合わせ",
           "無料,ゲーム,マージャン,mahjong,solitaire,ソロ,一人用,脳トレ,暇つぶし,シニア,大きい,クラシック,癒し,鯉,庭,毎日,頭の体操"),
    "ko": ("ko-KR", "ko", "마작 솔리테어: Jadewell", "오프라인 클래식 짝맞추기 퍼즐",
           "무료,게임,mahjong,solitaire,타일,큰,패,시니어,두뇌,힐링,잉어,정원,매일,혼자,연꽃,보드,젠,휴식"),
}


def main():
    play = json.loads((STORE / "play_listing.json").read_text(encoding="utf8"))
    version = re.search(r"^version: ([\d.]+)", (ROOT / "pubspec.yaml").read_text(encoding="utf8"), re.M)[1]

    def release_notes(v: str) -> dict[str, list[str]]:
        """The App Store lines of version [v] by language."""
        text = (STORE / f"release_notes_{v}.txt").read_text(encoding="utf8")
        return {
            lang: [n for i, n in enumerate(body.split("\n")) if i not in ANDROID_ONLY.get(v, ())]
            for lang, body in re.findall(r"<([\w-]+)>\n(.*?)\n</", text, re.S)
        }

    notes = release_notes(version)
    skipped = [release_notes(v) for v in SKIPPED.get(version, [])]
    # "Jadewell has a whole new look!", already translated.
    looks = dict(re.findall(r"<([\w-]+)>\n(.*?)\n</", (STORE / "release_notes_2.0.0.txt").read_text(encoding="utf8"), re.S))
    out, bad = {}, []
    for locale, (source, language, name, subtitle, keywords) in TEXTS.items():
        app = json.loads((ROOT / f"lib/ui/l10n/app_{language}.arb").read_text(encoding="utf8"))
        news = [*notes[source][:-1], *(line for old in skipped for line in old[source][:-1]), notes[source][-1]]
        full = "\n\n".join([
            play[source]["full"].strip(),
            f"{app['plusTrialButton'].rstrip('.')}. {app['plusTrialNote']}",
            f"{app['legalPrivacy']}: {SITE}/privacy\n{app['legalTerms']}: {SITE}/terms",
        ])
        out[locale] = {
            "name": name, "subtitle": subtitle, "keywords": keywords,
            "promo": f"{looks[source].split(chr(10))[0]} {play[source]['short']}", "description": full, "whats_new": "\n".join(news),
        }
        for key, limit in (("name", 30), ("subtitle", 30), ("keywords", 100), ("promo", 170), ("description", 4000), ("whats_new", 4000)):
            if len(out[locale][key]) > limit:
                bad.append(f"{locale} {key}: {len(out[locale][key])} > {limit}")
        words = [w.lower() for w in re.split(r"[\s,:]+", f"{name} {subtitle} {keywords}") if w]
        bad += [f"{locale} repeats {w}" for w in sorted({w for w in words if words.count(w) > 1})]
        print(locale, len(name), len(subtitle), len(keywords), len(out[locale]["promo"]), len(full))
    if bad:
        sys.exit("\n".join(bad))
    (STORE / "app_store_listing.json").write_text(json.dumps(out, ensure_ascii=False, indent=2) + "\n", encoding="utf8")


if __name__ == "__main__":
    main()
