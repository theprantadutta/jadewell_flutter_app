# Play store listing translations

> Replaced on 2026-12-29 by `store/play_listing.json` (15 languages, Koi Garden, words from
> `store/KEYWORDS.md`). Kept for history; do not enter these texts in Play Console.

Listing text for the Play Console custom store listings in Portuguese (Brazil), Spanish (Latin America and Spain),
Arabic and Turkish. Nothing here has been entered in Play Console yet.

**Source:** the live English listing in `docs/store/PLAY_LISTING_EN.md` (title, short description and full
description, copied from Play Console on 2026-12-15). Every full description below is a translation of that live
text, with two changes taken from its "Proposed change for the Plus release": the last paragraph is the proposed
Plus paragraph, and the layout section says a layout can be opened early "with a short video or Jadewell Plus".
So these translations match the English listing as it will read once the Plus build ships; enter them at the same
time as the English update (see below).

Chapter and layout names (Classics, Creatures, Wonders, Pyramid, Turtle, ...) use the in-app translations from
`lib/ui/l10n/app_<lang>.arb` (`chapterName*`, `layoutName*`), and helper and setting names (Hint, Undo, Shuffle,
Remove ads, Reduce motion, friend code) follow the app too, so the listing and the game use the same words. Spanish
uses `app_es.arb` for both es-419 and es-ES. "Jadewell" and "Jadewell Plus" are not translated.

Limits: title 30 characters, short description 80, full description 4000. The counts after each field are Unicode
code points, checked with a script. As with the English listing, the short descriptions avoid "new", "free",
"best" and prices in every language, because Play flags them as promotional keywords.

## Titles and search terms

| Listing | Title | Length | Why |
|---|---|---|---|
| en-US (live) | Mahjong Solitaire: Jadewell | 27 | Leads with the main search term. |
| pt-BR | Paciência Mahjong: Jadewell | 27 | Brazilian players search "mahjong" and "paciência mahjong". This matches the in-app subtitle. If Play Console search data later favours "mahjong solitário", swap that in (27 characters). |
| es-419 | Mahjong Solitario: Jadewell | 27 | "mahjong solitario" is the standard term in Mexico and Latin America. |
| es-ES | Mahjong Solitario: Jadewell | 27 | The same term is used in Spain. |
| ar | ماهجونغ سوليتير: Jadewell | 25 | "ماهجونغ" is the most common spelling in Arabic listings ("محجونغ" and "ماجونغ" also appear, but the description now follows the English text and no longer carries a keyword line). Jadewell stays in Latin script, matching the app. |
| tr | Mahjong Solitaire: Jadewell | 27 | Turkish players search the English term ("mahjong", "mahjong solitaire"). |

---

## English (en-US) update for the Plus release

The live English text is in `docs/store/PLAY_LISTING_EN.md`. When the Plus build ships, apply its "Proposed change
for the Plus release" to the English listing in Play Console: replace the last paragraph with the Plus paragraph,
and change "open one early by watching a short video" to "open one early with a short video or Jadewell Plus". The
translations below already include both changes, so update all six listings together.

---

## Portuguese (Brazil), pt-BR

**Title (27):** Paciência Mahjong: Jadewell

**Short description (78):** Paciência mahjong de combinar peças: tabuleiros relaxantes e um desafio diário

**Full description (1777):**

```
Jadewell é uma paciência mahjong tranquila e colorida. Toque em duas peças livres iguais para tirá-las e continue até o tabuleiro ficar vazio.

TODO TABULEIRO TEM SOLUÇÃO
Cada distribuição é feita para poder ser concluída. Se travar, desfaça uma jogada ou embaralhe as peças restantes num layout que ainda dá para terminar.

20 LAYOUTS FEITOS À MÃO
Jogue pelos Clássicos, Criaturas e Maravilhas: Pirâmide, Tartaruga, Fortaleza, Ponte, Caranguejo, Dragão, Borboleta, Gato e muito mais. Conclua tabuleiros para abrir novos layouts, ou abra um antes com um vídeo curto ou com o Jadewell Plus.

UM TABULEIRO DIÁRIO FRESQUINHO
Um tabuleiro diário diferente todo dia, a mesma distribuição para todos. Conclua para aumentar sua sequência e veja como seu tempo se compara ao dos outros.

RANKINGS E AMIGOS
Compare tempos nos rankings diário, semanal e de amigos. Adicione amigos com um código de amigo ou um link de convite.

AJUDA QUANDO VOCÊ PRECISAR
- Dicas destacam um par pronto para combinar
- Desfazer volta sua última jogada
- Embaralhar redistribui as peças restantes

GANHE ESTRELAS
Ganhe até três estrelas em cada tabuleiro pelo seu tempo e por usar poucas ajudas, e corra atrás dos seus melhores tempos.

FEITO PARA SER CONFORTÁVEL
- Tema claro e escuro
- Tamanho das peças ajustável
- Opção de reduzir animações
- Peças nítidas e amigáveis para daltônicos
- Celulares e tablets

Jogue como convidado, sem cadastro. Entre com Google, Apple ou e-mail se quiser guardar seu nome e seus resultados nos rankings.

Jadewell é gratuito para jogar, com anúncios. Compras únicas, sem assinaturas: Remover anúncios desliga os anúncios que aparecem sozinhos, e o Jadewell Plus também libera dicas, embaralhadas, desbloqueios e recuperação de sequência sem precisar assistir a vídeos.
```

---

## Spanish (Latin America), es-419

**Title (27):** Mahjong Solitario: Jadewell

**Short description (73):** Mahjong solitario de unir fichas: tableros relajantes y un desafío diario

**Full description (1754):**

```
Jadewell es un mahjong solitario tranquilo y colorido. Toca dos fichas libres iguales para quitarlas y sigue hasta dejar el tablero vacío.

TODOS LOS TABLEROS TIENEN SOLUCIÓN
Cada reparto está hecho para poder completarse. Si te atascas, deshaz una jugada o mezcla las fichas restantes en un diseño que todavía puedes terminar.

20 DISEÑOS HECHOS A MANO
Recorre Clásicos, Criaturas y Maravillas: Pirámide, Tortuga, Fortaleza, Puente, Cangrejo, Dragón, Mariposa, Gato y muchos más. Completa tableros para abrir nuevos diseños, o abre uno antes con un video corto o con Jadewell Plus.

UN TABLERO DIARIO DISTINTO
Un tablero diario nuevo cada día, con el mismo reparto para todos. Complétalo para mantener tu racha y ver cómo se compara tu tiempo.

CLASIFICACIONES Y AMIGOS
Compara tiempos en las clasificaciones diaria, semanal y de amigos. Agrega amigos con un código de amigo o un enlace de invitación.

AYUDAS CUANDO LAS NECESITES
- Las pistas resaltan un par listo para unir
- Deshacer anula tu última jugada
- Mezclar vuelve a repartir las fichas restantes

GANA ESTRELLAS
Gana hasta tres estrellas en cada tablero según tu tiempo y lo poco que uses las ayudas, y supera tus mejores tiempos.

PENSADO PARA TU COMODIDAD
- Tema claro y oscuro
- Tamaño de las fichas ajustable
- Opción de reducir movimiento
- Fichas claras, aptas para daltónicos
- Teléfonos y tablets

Juega como invitado, sin registrarte. Inicia sesión con Google, Apple o correo si quieres conservar tu nombre y tus resultados en las clasificaciones.

Jadewell es gratis y tiene anuncios. Compras únicas, sin suscripciones: Quitar anuncios desactiva los anuncios que aparecen solos, y Jadewell Plus además te da pistas, mezclas, desbloqueos y rachas salvadas sin tener que ver videos.
```

---

## Spanish (Spain), es-ES

Same title and short description as es-419. The full description changes only the words that read as Latin
American in Spain: "video" becomes "vídeo", "Agrega" becomes "Añade", and "Teléfonos y tablets" becomes "Móviles y
tablets".

**Title (27):** Mahjong Solitario: Jadewell

**Short description (73):** Mahjong solitario de unir fichas: tableros relajantes y un desafío diario

**Full description (1751):**

```
Jadewell es un mahjong solitario tranquilo y colorido. Toca dos fichas libres iguales para quitarlas y sigue hasta dejar el tablero vacío.

TODOS LOS TABLEROS TIENEN SOLUCIÓN
Cada reparto está hecho para poder completarse. Si te atascas, deshaz una jugada o mezcla las fichas restantes en un diseño que todavía puedes terminar.

20 DISEÑOS HECHOS A MANO
Recorre Clásicos, Criaturas y Maravillas: Pirámide, Tortuga, Fortaleza, Puente, Cangrejo, Dragón, Mariposa, Gato y muchos más. Completa tableros para abrir nuevos diseños, o abre uno antes con un vídeo corto o con Jadewell Plus.

UN TABLERO DIARIO DISTINTO
Un tablero diario nuevo cada día, con el mismo reparto para todos. Complétalo para mantener tu racha y ver cómo se compara tu tiempo.

CLASIFICACIONES Y AMIGOS
Compara tiempos en las clasificaciones diaria, semanal y de amigos. Añade amigos con un código de amigo o un enlace de invitación.

AYUDAS CUANDO LAS NECESITES
- Las pistas resaltan un par listo para unir
- Deshacer anula tu última jugada
- Mezclar vuelve a repartir las fichas restantes

GANA ESTRELLAS
Gana hasta tres estrellas en cada tablero según tu tiempo y lo poco que uses las ayudas, y supera tus mejores tiempos.

PENSADO PARA TU COMODIDAD
- Tema claro y oscuro
- Tamaño de las fichas ajustable
- Opción de reducir movimiento
- Fichas claras, aptas para daltónicos
- Móviles y tablets

Juega como invitado, sin registrarte. Inicia sesión con Google, Apple o correo si quieres conservar tu nombre y tus resultados en las clasificaciones.

Jadewell es gratis y tiene anuncios. Compras únicas, sin suscripciones: Quitar anuncios desactiva los anuncios que aparecen solos, y Jadewell Plus además te da pistas, mezclas, desbloqueos y rachas salvadas sin tener que ver vídeos.
```

---

## Arabic, ar

Arabic has no capital letters, so the section headings are plain lines. Paragraphs start with an Arabic word rather
than "Jadewell", so Play lays each one out right to left.

**Title (25):** ماهجونغ سوليتير: Jadewell

**Short description (56):** ماهجونغ سوليتير لمطابقة الأحجار: لوحات هادئة وتحدٍّ يومي

**Full description (1456):**

```
لعبة Jadewell هي ماهجونغ سوليتير هادئة وملوّنة. اضغط على حجرين حرّين متطابقين لإزالتهما، وتابع حتى تفرغ اللوحة.

كل لوحة قابلة للحل
كل توزيع مصمم بحيث يمكن إنهاؤه. إن علقت، تراجع عن نقلة أو اخلط الأحجار المتبقية في شكل لا يزال بإمكانك إنهاؤه.

20 شكلًا مصممًا يدويًا
العب عبر الكلاسيكيات والمخلوقات والعجائب: الهرم والسلحفاة والقلعة والجسر والسرطان والتنين والفراشة والقطة وغيرها. أنهِ اللوحات لتفتح أشكالًا جديدة، أو افتح أحدها مبكرًا بفيديو قصير أو مع Jadewell Plus.

لوحة يومية متجددة
لوحة يومية جديدة كل يوم، بالتوزيع نفسه للجميع. أنهِها لتبني سلسلتك وترى كيف يُقارَن وقتك بأوقات الآخرين.

لوحات الصدارة والأصدقاء
قارن أوقاتك في لوحات الصدارة اليومية والأسبوعية ولوحة الأصدقاء. أضف أصدقاءك برمز الصديق أو برابط دعوة.

مساعدة عند الحاجة
- التلميح يُبرز زوجًا جاهزًا للمطابقة
- التراجع يلغي نقلتك الأخيرة
- الخلط يعيد توزيع الأحجار المتبقية

اجمع النجوم
اجمع حتى ثلاث نجوم في كل لوحة حسب وقتك وقلة المساعدات التي استخدمتها، وحاول تحطيم أفضل أوقاتك.

مصممة لراحتك
- مظهر فاتح وداكن
- حجم وجه الحجر قابل للتعديل
- خيار تقليل الحركة
- أحجار واضحة تناسب من لديهم عمى الألوان
- للهواتف والأجهزة اللوحية

العب كضيف دون الحاجة إلى تسجيل. سجّل الدخول عبر Google أو Apple أو البريد الإلكتروني إن أردت الاحتفاظ باسمك ونتائجك في لوحات الصدارة.

اللعب في Jadewell مجاني مع إعلانات. مشتريات لمرة واحدة بلا اشتراكات: «إزالة الإعلانات» توقف الإعلانات التي تظهر من تلقاء نفسها، ويمنحك Jadewell Plus أيضًا التلميحات والخلط وفتح الأشكال وإصلاح السلاسل دون مشاهدة فيديوهات.
```

---

## Turkish, tr

**Title (27):** Mahjong Solitaire: Jadewell

**Short description (72):** Mahjong solitaire taş eşleştirme: rahatlatıcı tahtalar ve günlük bulmaca

**Full description (1665):**

```
Jadewell sakin ve renkli bir mahjong solitaire. Eşleşen iki serbest taşa dokunarak onları kaldır ve tahta boşalana kadar devam et.

HER TAHTA ÇÖZÜLEBİLİR
Her dağıtım bitirilebilecek şekilde hazırlanır. Takılırsan bir hamleyi geri al ya da kalan taşları yine bitirebileceğin bir düzene karıştır.

ELLE TASARLANMIŞ 20 DÜZEN
Klasikler, Canlılar ve Harikalar boyunca oyna: Piramit, Kaplumbağa, Kale, Köprü, Yengeç, Ejderha, Kelebek, Kedi ve daha fazlası. Yeni düzenleri açmak için tahtaları bitir ya da birini kısa bir videoyla veya Jadewell Plus ile erkenden aç.

HER GÜN TAZE BİR TAHTA
Her gün yeni bir günlük tahta, herkes için aynı dağıtım. Serini büyütmek için onu bitir ve süreni başkalarınınkiyle karşılaştır.

SIRALAMALAR VE ARKADAŞLAR
Günlük, haftalık ve arkadaş sıralamalarında sürelerini karşılaştır. Arkadaş kodu veya davet bağlantısıyla arkadaş ekle.

İHTİYACIN OLDUĞUNDA YARDIM
- İpucu, eşleşmeye hazır bir çifti gösterir
- Geri al, son hamleni geri alır
- Karıştır, kalan taşları yeniden dağıtır

YILDIZ KAZAN
Her tahtada süren ve ne kadar az yardım kullandığına göre üç yıldıza kadar kazan, en iyi sürelerinin peşine düş.

RAHAT OYNAMAN İÇİN
- Açık ve koyu tema
- Ayarlanabilir taş yüzü boyutu
- Hareketi azaltma seçeneği
- Net, renk körlüğü dostu taşlar
- Telefon ve tablet desteği

Üye olmadan misafir olarak oyna. Adını ve sıralama sonuçlarını korumak istersen Google, Apple veya e-postayla giriş yap.

Jadewell reklamlı ve ücretsiz oynanır. Tek seferlik satın alımlar, abonelik yok: Reklamları kaldır, kendiliğinden çıkan reklamları kapatır; Jadewell Plus ise ipuçlarını, karıştırmaları, kilit açmaları ve seri kurtarmaları video izlemeden de verir.
```
