# Store keywords

What people really type into Google Play, checked per country on 2026-12-29. `play_listing.json` uses these words.

## Tools

| Tool | Use |
|---|---|
| [AppTweak Keyword Suggest](https://www.apptweak.com/en/free-tools/keyword-auto-suggestions) | Real Google Play suggestions per country and language, no account. One search is about 27 requests: leave 80 s between searches, or it answers "No suggestions" (really HTTP 429). Pick the store first, wait, then the country: changing the store resets the country. |
| AppBrain, `https://www.appbrain.com/keyword-search?q=<word>&country=<cc>` | Top apps for a word and how hard it is. A new word takes about 10 s. |

A suggestion proves that people type it, not how many do. AppBrain's difficulty is the combined downloads of the top 10.

## How hard

| Word | Country | Top 10 downloads a month | Difficulty |
|---|---|---|---|
| mahjong solitaire | USA | 240K | Easy |
| mahjong solitaire | Germany, France, Brazil | 575K | Medium |
| mahjong solitaire classic | USA | 590K | Medium |
| mahjong solitario | Spain, Italy, Brazil | 25M to 27M | Hard |
| mahjong offline | USA | 27M | Hard |
| mahjong daily | USA | 25M | Hard |
| mahjong classic | Brazil | 22M | Hard |
| 麻雀ソリティア | Japan | 27M | Hard |

So the title leads with "Mahjong Solitaire" wherever the Latin alphabet is used. The hard words go in the
descriptions, where they help with longer searches.

## What people type

| Market | Words |
|---|---|
| USA | mahjong solitaire classic / free offline / for seniors / big tiles / no ads; mahjong games free offline |
| Brazil | mahjong solitaire; mahjong offline; mahjong para idosos; mahjong classic. Not "paciência mahjong" |
| Mexico | mahjong solitaire; mahjong sin internet; mahjong para adultos; mahjong fichas grandes (US Spanish) |
| Spain | mahjong solitaire; mahjong solitario; mahjong clásico; mahjong sin internet; mahjong fichas grandes; mahjong para adultos mayores |
| Germany | mahjong solitaire; mahjong klassisch; mahjong offline; mahjong für senioren; mahjong große kacheln |
| France | mahjong solitaire; mahjong classic; mahjong hors ligne; mahjong senior; mahjong adulte |
| Italy | mahjong solitaire; mahjong classico; mahjong offline; mahjong per anziani |
| Indonesia | game mahjong; mahjong klasik; mahjong offline; mahjong game offline |
| Poland | mahjong klasyczny pasjans; mahjong solitaire; mahjong dla seniorów; mahjong offline |
| Turkey | mahjong solitaire; mahjong eşleştirme; mahjong klasik; mahjong internetsiz |
| Russia | маджонг классический без интернета; маджонг пасьянс |
| Arabic (Saudi Arabia) | ما جونغ سوليتير; ما جونغ بدون نت. Written with a space, not "ماهجونغ" |
| India | mahjong solitaire games; mahjong games free offline; mahjong classic; mahjong puzzle. Typed in English |
| Japan | 麻雀 パズル; 麻雀 オフライン; 麻雀 無料 オフライン |
| Korea | 마작 솔리테어; 마작 솔리테어 클래식; 마작 퍼즐; 마작 게임 |

Not covered by the tool: Bangladesh. Its text follows India's.

## Rules

- "No ads" is searched everywhere, but Jadewell shows ads between boards and on return to the app, so never claim it
  alone. True, and in every description: "No ads while you play a board".
- Leave out 上海 in Japan (a Sunsoft game series) and 사천성 in Korea (a different game, where tiles are joined by a line).
- No other game's name, no word lists, no claim that isn't true. "Offline" and "big tiles" are true: every board
  works without internet, and Settings has a large tile picture.
- Title up to 30 characters, short description up to 80.
- Compare store visitors for the 4 weeks after the change with the 4 weeks before (Play Console, Store performance).
