"""Writes docs/store/play_listing.json, the Google Play texts of every language.

    python tool/store/listing.py

The full descriptions share one structure, so each language only holds its
sentences. Words come from docs/store/KEYWORDS.md; every claim must be true of
the app. Limits: title 30, short description 80, full description 4000.
"""

import json
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "docs" / "store" / "play_listing.json"

# locale: title, short, intro, (heading, text) x6, helpers, stars, comfort, guest, price
TEXTS = {
    "en-US": (
        "Mahjong Solitaire: Jadewell",
        "Classic mahjong solitaire in a calm koi garden. Play offline, with big tiles.",
        "Jadewell is a relaxing mahjong solitaire set in a quiet koi garden. Tap two matching free tiles to clear them, and keep going until the board is empty.",
        ("EVERY BOARD CAN BE CLEARED", "Every deal is built so it can be finished. If you get stuck, undo a move or shuffle the remaining tiles into a layout you can still clear."),
        ("PLAY OFFLINE", "Every board works without internet, the daily one too. You only need a connection for leaderboards and friends."),
        ("20 HAND-BUILT LAYOUTS", "Play through Classics, Creatures and Wonders: Pyramid, Turtle, Fortress, Bridge, Crab, Dragon, Butterfly, Cat and more. Clear boards to open new layouts, or open one early with a short video or Jadewell Plus."),
        ("A FRESH DAILY BOARD", "A new mahjong puzzle every day, the same deal for everyone. Clear it to build your streak and see how your time compares."),
        ("LEADERBOARDS AND FRIENDS", "Compare times on the daily, weekly and friends leaderboards. Add friends with a friend code or an invite link."),
        ("HELP WHEN YOU WANT IT", ["Hint highlights a pair that's ready to match", "Undo takes back your last move", "Shuffle deals the remaining tiles again", "Earn up to three stars on every board"]),
        ("EASY ON THE EYES", ["Big tile pictures if you want them, for adults and seniors alike", "Light and dark themes", "Reduce motion option", "Clear, colour-blind-friendly tiles", "Made for phones and tablets, in 15 languages"]),
        "Play as a guest, no sign-up needed. Sign in with Google, Apple or email if you want to keep your name and leaderboard results.",
        "Jadewell is free to play with ads. One-time purchases, no subscriptions: Remove ads turns off the ads that appear on their own, and Jadewell Plus also gives you hints, shuffles, unlocks and streak repairs without watching videos.",
    ),
    "es-419": (
        "Mahjong Solitaire: Jadewell",
        "Mahjong solitario clásico en un jardín koi. Juega sin internet, fichas grandes.",
        "Jadewell es un mahjong solitario relajante en un tranquilo jardín koi. Toca dos fichas libres iguales para quitarlas y sigue hasta dejar el tablero vacío.",
        ("TODO TABLERO TIENE SOLUCIÓN", "Cada reparto está hecho para poder completarse. Si te atascas, deshaz una jugada o mezcla las fichas restantes en un diseño que todavía puedes terminar."),
        ("JUEGA SIN INTERNET", "Todos los tableros funcionan sin conexión, también el diario. Solo necesitas internet para las clasificaciones y los amigos."),
        ("20 DISEÑOS HECHOS A MANO", "Recorre Clásicos, Criaturas y Maravillas: Pirámide, Tortuga, Fortaleza, Puente, Cangrejo, Dragón, Mariposa, Gato y más. Completa tableros para abrir nuevos diseños, o abre uno antes con un video corto o con Jadewell Plus."),
        ("UN TABLERO NUEVO CADA DÍA", "Un mahjong diario con el mismo reparto para todos. Complétalo para mantener tu racha y ver cómo se compara tu tiempo."),
        ("CLASIFICACIONES Y AMIGOS", "Compara tiempos en las clasificaciones diaria, semanal y de amigos. Agrega amigos con un código de amigo o un enlace de invitación."),
        ("AYUDA CUANDO LA QUIERAS", ["Pista resalta un par listo para unir", "Deshacer anula tu última jugada", "Mezclar vuelve a repartir las fichas restantes", "Gana hasta tres estrellas en cada tablero"]),
        ("CÓMODO PARA LA VISTA", ["Fichas con dibujos grandes si las prefieres, ideal para adultos y mayores", "Tema claro y oscuro", "Opción de reducir movimiento", "Fichas claras, aptas para daltónicos", "Para teléfonos y tablets, en 15 idiomas"]),
        "Juega como invitado, sin registrarte. Inicia sesión con Google, Apple o correo si quieres conservar tu nombre y tus resultados en las clasificaciones.",
        "Jadewell es gratis y tiene anuncios. Compras únicas, sin suscripciones: Quitar anuncios desactiva los anuncios que aparecen solos, y Jadewell Plus además te da pistas, mezclas, desbloqueos y rachas salvadas sin tener que ver videos.",
    ),
    "pt-BR": (
        "Mahjong Solitaire: Jadewell",
        "Mahjong clássico num jardim de carpas. Jogue offline, com peças grandes.",
        "Jadewell é um mahjong solitaire relaxante, a clássica paciência mahjong, num jardim de carpas tranquilo. Toque em duas peças livres iguais para tirá-las e continue até o tabuleiro ficar vazio.",
        ("TODO TABULEIRO TEM SOLUÇÃO", "Cada distribuição é feita para poder ser concluída. Se travar, desfaça uma jogada ou embaralhe as peças restantes num layout que ainda dá para terminar."),
        ("JOGUE OFFLINE", "Todos os tabuleiros funcionam sem internet, até o diário. Você só precisa de conexão para os rankings e os amigos."),
        ("20 LAYOUTS FEITOS À MÃO", "Jogue pelos Clássicos, Criaturas e Maravilhas: Pirâmide, Tartaruga, Fortaleza, Ponte, Caranguejo, Dragão, Borboleta, Gato e mais. Conclua tabuleiros para abrir novos layouts, ou abra um antes com um vídeo curto ou com o Jadewell Plus."),
        ("UM TABULEIRO NOVO TODO DIA", "Um mahjong diário com a mesma distribuição para todos. Conclua para aumentar sua sequência e veja como seu tempo se compara."),
        ("RANKINGS E AMIGOS", "Compare tempos nos rankings diário, semanal e de amigos. Adicione amigos com um código de amigo ou um link de convite."),
        ("AJUDA QUANDO VOCÊ QUISER", ["Dica destaca um par pronto para combinar", "Desfazer volta sua última jogada", "Embaralhar redistribui as peças restantes", "Ganhe até três estrelas em cada tabuleiro"]),
        ("CONFORTÁVEL PARA OS OLHOS", ["Peças com desenhos grandes, se preferir, para adultos e idosos", "Tema claro e escuro", "Opção de reduzir animações", "Peças nítidas e amigáveis para daltônicos", "Para celulares e tablets, em 15 idiomas"]),
        "Jogue como convidado, sem cadastro. Entre com Google, Apple ou e-mail se quiser guardar seu nome e seus resultados nos rankings.",
        "Jadewell é gratuito para jogar, com anúncios. Compras únicas, sem assinaturas: Remover anúncios desliga os anúncios que aparecem sozinhos, e o Jadewell Plus também libera dicas, embaralhadas, desbloqueios e recuperação de sequência sem precisar assistir a vídeos.",
    ),
    "de-DE": (
        "Mahjong Solitaire: Jadewell",
        "Klassisches Mahjong im ruhigen Koi-Garten. Offline spielbar, große Steine.",
        "Jadewell ist ein entspanntes Mahjong Solitaire in einem stillen Koi-Garten. Tippe auf zwei gleiche freie Steine, um sie abzuräumen, bis das Brett leer ist.",
        ("JEDES BRETT IST LÖSBAR", "Jedes Brett ist so gelegt, dass es aufgeht. Wenn du festhängst, nimm einen Zug zurück oder mische die übrigen Steine zu einem Brett, das du noch schaffen kannst."),
        ("OFFLINE SPIELEN", "Alle Bretter funktionieren ohne Internet, auch das Tagesbrett. Nur für Ranglisten und Freunde brauchst du eine Verbindung."),
        ("20 HANDGEBAUTE LAYOUTS", "Spiele dich durch Klassiker, Tierwelt und Wunder: Pyramide, Schildkröte, Festung, Brücke, Krabbe, Drache, Schmetterling, Katze und mehr. Räume Bretter ab, um neue Layouts zu öffnen, oder öffne eines früher mit einem kurzen Video oder mit Jadewell Plus."),
        ("JEDEN TAG EIN NEUES BRETT", "Ein tägliches Mahjong-Rätsel, für alle gleich gemischt. Schaffe es, baue deine Serie aus und vergleiche deine Zeit."),
        ("RANGLISTEN UND FREUNDE", "Vergleiche Zeiten in der Tages-, Wochen- und Freundesrangliste. Füge Freunde per Freundescode oder Einladungslink hinzu."),
        ("HILFE, WENN DU SIE WILLST", ["Tipp zeigt ein freies Paar", "Rückgängig nimmt deinen letzten Zug zurück", "Mischen verteilt die übrigen Steine neu", "Hol dir bis zu drei Sterne pro Brett"]),
        ("ANGENEHM FÜR DIE AUGEN", ["Auf Wunsch große Motive auf den Steinen, auch für Senioren gut lesbar", "Helles und dunkles Design", "Option für weniger Bewegung", "Klare Steine, geeignet bei Farbenblindheit", "Für Smartphone und Tablet, in 15 Sprachen"]),
        "Spiele als Gast, ganz ohne Anmeldung. Melde dich mit Google, Apple oder E-Mail an, wenn du deinen Namen und deine Ranglistenergebnisse behalten möchtest.",
        "Jadewell ist kostenlos und enthält Werbung. Einmalige Käufe, kein Abo: „Werbung entfernen“ schaltet die Werbung ab, die von selbst erscheint. Mit Jadewell Plus bekommst du außerdem Tipps, Mischen, neue Layouts und gerettete Serien ohne Videos.",
    ),
    "fr-FR": (
        "Mahjong Solitaire: Jadewell",
        "Mahjong classique dans un jardin de koïs. Jouez hors ligne, grandes tuiles.",
        "Jadewell est un mahjong solitaire relaxant dans un paisible jardin de koïs. Touchez deux tuiles libres identiques pour les retirer, jusqu’à vider le plateau.",
        ("CHAQUE PLATEAU A UNE SOLUTION", "Chaque distribution est conçue pour pouvoir être terminée. En cas de blocage, annulez un coup ou mélangez les tuiles restantes pour obtenir un plateau encore faisable."),
        ("JOUEZ HORS LIGNE", "Tous les plateaux fonctionnent sans connexion, même celui du jour. Internet ne sert qu’aux classements et aux amis."),
        ("20 PLATEAUX FAITS MAIN", "Parcourez Classiques, Créatures et Merveilles : Pyramide, Tortue, Forteresse, Pont, Crabe, Dragon, Papillon, Chat et d’autres. Terminez des plateaux pour en ouvrir de nouveaux, ou ouvrez-en un plus tôt avec une courte vidéo ou Jadewell Plus."),
        ("UN NOUVEAU PLATEAU CHAQUE JOUR", "Un mahjong du jour, avec la même distribution pour tous. Terminez-le pour prolonger votre série et comparer votre temps."),
        ("CLASSEMENTS ET AMIS", "Comparez vos temps dans les classements du jour, de la semaine et entre amis. Ajoutez des amis avec un code ami ou un lien d’invitation."),
        ("DE L’AIDE QUAND VOUS VOULEZ", ["Indice montre une paire libre", "Annuler revient sur votre dernier coup", "Mélanger redistribue les tuiles restantes", "Gagnez jusqu’à trois étoiles par plateau"]),
        ("AGRÉABLE POUR LES YEUX", ["De grands motifs sur les tuiles si vous le souhaitez, pour adultes et seniors", "Thèmes clair et sombre", "Option pour réduire les animations", "Tuiles nettes, adaptées au daltonisme", "Pour téléphones et tablettes, en 15 langues"]),
        "Jouez en invité, sans inscription. Connectez-vous avec Google, Apple ou par e-mail pour garder votre nom et vos résultats dans les classements.",
        "Jadewell est gratuit, avec des publicités. Achats uniques, sans abonnement : « Supprimer les pubs » retire les publicités qui apparaissent d’elles-mêmes, et Jadewell Plus offre aussi indices, mélanges, plateaux et séries sauvées sans regarder de vidéos.",
    ),
    "it-IT": (
        "Mahjong Solitaire: Jadewell",
        "Mahjong classico in un quieto giardino di koi. Gioca offline, tessere grandi.",
        "Jadewell è un solitario mahjong rilassante in un tranquillo giardino di koi. Tocca due tessere libere uguali per toglierle e continua finché il tabellone è vuoto.",
        ("OGNI TABELLONE È RISOLVIBILE", "Ogni partita è costruita per poter essere completata. Se ti blocchi, annulla una mossa o mescola le tessere rimaste in uno schema ancora risolvibile."),
        ("GIOCA OFFLINE", "Tutti i tabelloni funzionano senza internet, anche quello del giorno. La connessione serve solo per classifiche e amici."),
        ("20 SCHEMI FATTI A MANO", "Gioca tra Classici, Creature e Meraviglie: Piramide, Tartaruga, Fortezza, Ponte, Granchio, Drago, Farfalla, Gatto e altri. Completa i tabelloni per aprire nuovi schemi, o aprine uno prima con un breve video o con Jadewell Plus."),
        ("UN TABELLONE NUOVO OGNI GIORNO", "Un mahjong al giorno, uguale per tutti. Completalo per allungare la tua serie e confrontare il tuo tempo."),
        ("CLASSIFICHE E AMICI", "Confronta i tempi nelle classifiche del giorno, della settimana e degli amici. Aggiungi amici con un codice amico o un link di invito."),
        ("AIUTO QUANDO VUOI", ["Indizio evidenzia una coppia libera", "Annulla ritira l’ultima mossa", "Mescola ridistribuisce le tessere rimaste", "Ottieni fino a tre stelle per tabellone"]),
        ("RIPOSANTE PER GLI OCCHI", ["Tessere con disegni grandi se le preferisci, per adulti e anziani", "Tema chiaro e scuro", "Opzione per ridurre il movimento", "Tessere nitide, adatte ai daltonici", "Per telefoni e tablet, in 15 lingue"]),
        "Gioca come ospite, senza registrarti. Accedi con Google, Apple o e-mail se vuoi conservare il nome e i risultati in classifica.",
        "Jadewell è gratis con annunci. Acquisti una tantum, nessun abbonamento: Rimuovi annunci toglie gli annunci che compaiono da soli, e Jadewell Plus ti dà anche indizi, mescolate, sblocchi e serie salvate senza guardare video.",
    ),
    "id": (
        "Mahjong Solitaire: Jadewell",
        "Game mahjong klasik di taman koi yang tenang. Main offline, ubin besar.",
        "Jadewell adalah game mahjong solitaire santai di taman koi yang tenang. Ketuk dua ubin bebas yang sama untuk menghapusnya, sampai papan kosong.",
        ("SETIAP PAPAN BISA DISELESAIKAN", "Setiap susunan dibuat agar bisa dituntaskan. Kalau buntu, urungkan langkah atau acak ubin yang tersisa menjadi susunan yang masih bisa diselesaikan."),
        ("MAIN OFFLINE", "Semua papan bisa dimainkan tanpa internet, termasuk papan harian. Koneksi hanya perlu untuk papan peringkat dan teman."),
        ("20 SUSUNAN BUATAN TANGAN", "Mainkan Klasik, Makhluk, dan Keajaiban: Piramida, Kura-kura, Benteng, Jembatan, Kepiting, Naga, Kupu-kupu, Kucing, dan lainnya. Selesaikan papan untuk membuka susunan baru, atau buka lebih awal dengan video singkat atau Jadewell Plus."),
        ("PAPAN BARU SETIAP HARI", "Satu teka-teki mahjong setiap hari, susunannya sama untuk semua orang. Selesaikan untuk menambah rentetanmu dan bandingkan waktumu."),
        ("PAPAN PERINGKAT DAN TEMAN", "Bandingkan waktu di papan peringkat harian, mingguan, dan teman. Tambah teman dengan kode teman atau tautan undangan."),
        ("BANTUAN SAAT PERLU", ["Petunjuk menyorot pasangan yang siap dicocokkan", "Urungkan membatalkan langkah terakhir", "Acak menyusun ulang ubin yang tersisa", "Raih hingga tiga bintang di setiap papan"]),
        ("NYAMAN DI MATA", ["Gambar ubin bisa diperbesar, enak untuk dewasa dan lansia", "Tema terang dan gelap", "Opsi mengurangi gerakan", "Ubin jelas dan ramah buta warna", "Untuk ponsel dan tablet, dalam 15 bahasa"]),
        "Main sebagai tamu tanpa daftar. Masuk dengan Google, Apple, atau email kalau ingin menyimpan nama dan hasil peringkatmu.",
        "Jadewell gratis dimainkan dengan iklan. Pembelian sekali bayar, tanpa langganan: Hapus iklan mematikan iklan yang muncul sendiri, dan Jadewell Plus juga memberi petunjuk, acak, buka susunan, dan penyelamat rentetan tanpa menonton video.",
    ),
    "pl-PL": (
        "Mahjong Solitaire: Jadewell",
        "Klasyczny pasjans mahjong w ogrodzie koi. Graj offline, duże kafelki.",
        "Jadewell to relaksujący mahjong solitaire, czyli pasjans mahjong, w spokojnym ogrodzie z karpiami koi. Dotknij dwóch jednakowych wolnych kafelków, aby je usunąć, i graj, aż plansza będzie pusta.",
        ("KAŻDĄ PLANSZĘ DA SIĘ UŁOŻYĆ", "Każdy układ jest tak rozdany, że można go ukończyć. Gdy utkniesz, cofnij ruch albo przetasuj pozostałe kafelki w układ, który nadal da się ułożyć."),
        ("GRAJ OFFLINE", "Wszystkie plansze działają bez internetu, także plansza dnia. Połączenie jest potrzebne tylko do rankingów i znajomych."),
        ("20 RĘCZNIE UŁOŻONYCH PLANSZ", "Przejdź przez Klasykę, Stworzenia i Cuda: Piramida, Żółw, Twierdza, Most, Krab, Smok, Motyl, Kot i inne. Układaj plansze, aby odblokować kolejne, albo otwórz jedną wcześniej dzięki krótkiemu filmowi lub Jadewell Plus."),
        ("NOWA PLANSZA KAŻDEGO DNIA", "Codzienna łamigłówka mahjong, taka sama dla wszystkich. Ułóż ją, przedłuż serię i porównaj swój czas."),
        ("RANKINGI I ZNAJOMI", "Porównuj czasy w rankingu dnia, tygodnia i znajomych. Dodawaj znajomych kodem lub linkiem z zaproszeniem."),
        ("POMOC, KIEDY JEJ CHCESZ", ["Podpowiedź pokazuje wolną parę", "Cofnij wycofuje ostatni ruch", "Tasuj rozdaje pozostałe kafelki na nowo", "Zdobądź do trzech gwiazdek na każdej planszy"]),
        ("PRZYJAZNA DLA OCZU", ["Duże wzory na kafelkach, jeśli wolisz, wygodne także dla seniorów", "Jasny i ciemny motyw", "Opcja ograniczenia ruchu", "Czytelne kafelki, przyjazne dla daltonistów", "Na telefony i tablety, w 15 językach"]),
        "Graj jako gość, bez rejestracji. Zaloguj się przez Google, Apple lub e-mail, jeśli chcesz zachować nazwę i wyniki w rankingach.",
        "Jadewell jest darmowy i zawiera reklamy. Zakupy jednorazowe, bez subskrypcji: „Usuń reklamy” wyłącza reklamy, które pojawiają się same, a Jadewell Plus daje też podpowiedzi, tasowania, odblokowania i ratowanie serii bez oglądania filmów.",
    ),
    "tr-TR": (
        "Mahjong Solitaire: Jadewell",
        "Koi bahçesinde klasik mahjong eşleştirme. İnternetsiz oyna, büyük taşlar.",
        "Jadewell, sakin bir koi bahçesinde geçen dinlendirici bir mahjong solitaire oyunu. Eşleşen iki serbest taşa dokunarak onları kaldır ve tahta boşalana kadar devam et.",
        ("HER TAHTA ÇÖZÜLEBİLİR", "Her dağıtım bitirilebilecek şekilde hazırlanır. Takılırsan bir hamleyi geri al ya da kalan taşları yine bitirebileceğin bir düzene karıştır."),
        ("İNTERNETSİZ OYNA", "Günlük tahta dahil bütün tahtalar internet olmadan çalışır. Bağlantı yalnızca sıralamalar ve arkadaşlar için gerekir."),
        ("ELLE HAZIRLANMIŞ 20 DİZİLİM", "Klasikler, Canlılar ve Harikalar boyunca oyna: Piramit, Kaplumbağa, Kale, Köprü, Yengeç, Ejderha, Kelebek, Kedi ve daha fazlası. Yeni dizilimler açmak için tahtaları bitir ya da birini kısa bir videoyla veya Jadewell Plus ile erkenden aç."),
        ("HER GÜN YENİ BİR TAHTA", "Her gün yeni bir mahjong bulmacası, herkes için aynı dağıtım. Serini büyütmek için bitir ve süreni karşılaştır."),
        ("SIRALAMALAR VE ARKADAŞLAR", "Günlük, haftalık ve arkadaş sıralamalarında sürelerini karşılaştır. Arkadaş kodu veya davet bağlantısıyla arkadaş ekle."),
        ("İSTEDİĞİNDE YARDIM", ["İpucu, eşleşmeye hazır bir çifti gösterir", "Geri al, son hamleni geri alır", "Karıştır, kalan taşları yeniden dağıtır", "Her tahtada üç yıldıza kadar kazan"]),
        ("GÖZ YORMAZ", ["İstersen büyük taş resimleri; yetişkinler ve yaşlılar için rahat", "Açık ve koyu tema", "Hareketi azaltma seçeneği", "Net, renk körlüğü dostu taşlar", "Telefon ve tablet için, 15 dilde"]),
        "Üye olmadan misafir olarak oyna. Adını ve sıralama sonuçlarını korumak istersen Google, Apple veya e-postayla giriş yap.",
        "Jadewell reklamlı ve ücretsiz oynanır. Tek seferlik satın alımlar, abonelik yok: Reklamları kaldır, kendiliğinden çıkan reklamları kapatır; Jadewell Plus ise ipuçlarını, karıştırmaları, kilit açmaları ve seri kurtarmaları video izlemeden de verir.",
    ),
    "ru-RU": (
        "Маджонг пасьянс: Jadewell",
        "Классический маджонг в тихом саду кои. Играйте без интернета, крупные плитки.",
        "Jadewell — спокойный маджонг-пасьянс (mahjong solitaire) в тихом саду с карпами кои. Нажимайте на две одинаковые свободные плитки, чтобы убрать их, пока поле не опустеет.",
        ("КАЖДЫЙ РАСКЛАД РЕШАЕМ", "Любой расклад собран так, что его можно пройти. Если застряли, отмените ход или перемешайте оставшиеся плитки: новый расклад тоже можно закончить."),
        ("БЕЗ ИНТЕРНЕТА", "Все расклады работают без интернета, даже расклад дня. Связь нужна только для рейтингов и друзей."),
        ("20 РАСКЛАДОВ РУЧНОЙ РАБОТЫ", "Классика, Существа и Чудеса: пирамида, черепаха, крепость, мост, краб, дракон, бабочка, кошка и другие. Проходите расклады, чтобы открывать новые, или откройте любой раньше за короткое видео или с Jadewell Plus."),
        ("НОВЫЙ РАСКЛАД КАЖДЫЙ ДЕНЬ", "Ежедневный маджонг, одинаковый для всех. Пройдите его, продлите серию и сравните своё время."),
        ("РЕЙТИНГИ И ДРУЗЬЯ", "Сравнивайте время в рейтингах дня, недели и друзей. Добавляйте друзей по коду или ссылке-приглашению."),
        ("ПОМОЩЬ, КОГДА НУЖНА", ["Подсказка покажет свободную пару", "«Отменить» вернёт последний ход", "«Перемешать» заново разложит оставшиеся плитки", "До трёх звёзд за каждый расклад"]),
        ("ЛЕГКО ДЛЯ ГЛАЗ", ["Крупный рисунок на плитках по желанию, удобно и пожилым", "Светлая и тёмная темы", "Режим с меньшим движением", "Чёткие плитки, подходят при дальтонизме", "Для телефонов и планшетов, на 15 языках"]),
        "Играйте как гость, без регистрации. Войдите через Google, Apple или почту, если хотите сохранить имя и результаты в рейтингах.",
        "Играть в Jadewell можно бесплатно, с рекламой. Разовые покупки, без подписок: «Убрать рекламу» отключает рекламу, которая появляется сама, а Jadewell Plus ещё даёт подсказки, перемешивания, новые расклады и спасение серии без просмотра видео.",
    ),
    "ar": (
        "ما جونغ سوليتير: Jadewell",
        "ما جونغ كلاسيكي في حديقة كوي هادئة. العب بدون نت، مع أحجار كبيرة.",
        "لعبة Jadewell هي ما جونغ سوليتير (ماهجونغ، mahjong solitaire) مريحة في حديقة كوي هادئة. اضغط على حجرين حرّين متطابقين لإزالتهما، وتابع حتى تفرغ اللوحة.",
        ("كل لوحة لها حل", "كل توزيع مصمم بحيث يمكن إنهاؤه. إن علقت، تراجع عن نقلة أو اخلط الأحجار المتبقية في شكل لا يزال بإمكانك إنهاؤه."),
        ("العب بدون نت", "كل اللوحات تعمل بدون إنترنت، حتى اللوحة اليومية. لا تحتاج إلى الاتصال إلا للوحات الصدارة والأصدقاء."),
        ("20 شكلًا مصممًا يدويًا", "العب عبر الكلاسيكيات والمخلوقات والعجائب: الهرم والسلحفاة والقلعة والجسر والسرطان والتنين والفراشة والقطة وغيرها. أنهِ اللوحات لتفتح أشكالًا جديدة، أو افتح أحدها مبكرًا بفيديو قصير أو مع Jadewell Plus."),
        ("لوحة جديدة كل يوم", "لغز ماهجونغ يومي بالتوزيع نفسه للجميع. أنهِه لتبني سلسلتك وترى كيف يُقارَن وقتك بأوقات الآخرين."),
        ("لوحات الصدارة والأصدقاء", "قارن أوقاتك في لوحات الصدارة اليومية والأسبوعية ولوحة الأصدقاء. أضف أصدقاءك برمز الصديق أو برابط دعوة."),
        ("مساعدة عند الحاجة", ["التلميح يُبرز زوجًا جاهزًا للمطابقة", "التراجع يلغي نقلتك الأخيرة", "الخلط يعيد توزيع الأحجار المتبقية", "اجمع حتى ثلاث نجوم في كل لوحة"]),
        ("مريحة للعين", ["رسوم كبيرة على الأحجار إن أردت، مناسبة للكبار وكبار السن", "مظهر فاتح وداكن", "خيار تقليل الحركة", "أحجار واضحة تناسب من لديهم عمى الألوان", "للهواتف والأجهزة اللوحية، وبـ15 لغة"]),
        "العب كضيف دون الحاجة إلى تسجيل. سجّل الدخول عبر Google أو Apple أو البريد الإلكتروني إن أردت الاحتفاظ باسمك ونتائجك في لوحات الصدارة.",
        "اللعب في Jadewell مجاني مع إعلانات. مشتريات لمرة واحدة بلا اشتراكات: «إزالة الإعلانات» توقف الإعلانات التي تظهر من تلقاء نفسها، ويمنحك Jadewell Plus أيضًا التلميحات والخلط وفتح الأشكال وإصلاح السلاسل دون مشاهدة فيديوهات.",
    ),
    "hi-IN": (
        "Mahjong Solitaire: Jadewell",
        "शांत कोइ बगीचे में क्लासिक माहजोंग गेम। ऑफ़लाइन खेलें, बड़ी टाइलें।",
        "Jadewell शांत कोइ बगीचे में बना एक सुकून भरा माहजोंग सॉलिटेयर (mahjong solitaire) गेम है। दो एक जैसी खुली टाइलों पर टैप करके उन्हें हटाएँ और बोर्ड खाली होने तक खेलते रहें।",
        ("हर बोर्ड पूरा हो सकता है", "हर बोर्ड ऐसे बनाया जाता है कि उसे पूरा किया जा सके। अटक जाएँ तो चाल वापस लें या बची टाइलों को शफ़ल करें, नया बोर्ड भी पूरा हो सकेगा।"),
        ("ऑफ़लाइन खेलें", "सभी बोर्ड बिना इंटरनेट चलते हैं, डेली बोर्ड भी। इंटरनेट सिर्फ़ लीडरबोर्ड और दोस्तों के लिए चाहिए।"),
        ("हाथ से बने 20 डिज़ाइन", "क्लासिक, जीव-जंतु और अजूबे खेलें: पिरामिड, कछुआ, किला, पुल, केकड़ा, ड्रैगन, तितली, बिल्ली और कई और। बोर्ड पूरे करके नए डिज़ाइन खोलें, या छोटे वीडियो या Jadewell Plus से पहले ही खोल लें।"),
        ("हर दिन नया बोर्ड", "रोज़ एक माहजोंग पज़ल, सबके लिए एक जैसा। इसे पूरा करके स्ट्रीक बढ़ाएँ और अपने समय की तुलना करें।"),
        ("लीडरबोर्ड और दोस्त", "आज, इस हफ़्ते और दोस्तों के लीडरबोर्ड पर समय की तुलना करें। फ़्रेंड कोड या इनवाइट लिंक से दोस्त जोड़ें।"),
        ("जब चाहें, मदद लें", ["हिंट मिलने वाला जोड़ा दिखाता है", "अनडू आपकी पिछली चाल वापस लेता है", "शफ़ल बची टाइलों को फिर से लगाता है", "हर बोर्ड पर तीन स्टार तक पाएँ"]),
        ("आँखों के लिए आरामदायक", ["चाहें तो टाइलों के चित्र बड़े करें, बड़ों और बुज़ुर्गों के लिए आसान", "लाइट और डार्क थीम", "एनिमेशन कम करने का विकल्प", "साफ़ टाइलें, कलर ब्लाइंड लोगों के लिए भी", "फ़ोन और टैबलेट के लिए, 15 भाषाओं में"]),
        "बिना साइन अप किए मेहमान की तरह खेलें। अपना नाम और लीडरबोर्ड के नतीजे रखने हों तो Google, Apple या ईमेल से साइन इन करें।",
        "Jadewell विज्ञापनों के साथ मुफ़्त है। एक बार की खरीदारी, कोई सब्सक्रिप्शन नहीं: विज्ञापन हटाएँ से अपने आप आने वाले विज्ञापन बंद हो जाते हैं, और Jadewell Plus में हिंट, शफ़ल, नए डिज़ाइन और स्ट्रीक बचाना भी बिना वीडियो देखे मिलता है।",
    ),
    "bn-BD": (
        "Mahjong Solitaire: Jadewell",
        "শান্ত কোই বাগানে ক্লাসিক মাহজং গেম। অফলাইনে খেলুন, বড় টাইল।",
        "Jadewell হলো শান্ত কোই বাগানে সাজানো একটি আরামের মাহজং সলিটেয়ার (mahjong solitaire) গেম। একই রকম দুটি খোলা টাইলে ট্যাপ করে সেগুলো সরান, বোর্ড খালি হওয়া পর্যন্ত খেলুন।",
        ("প্রতিটি বোর্ডই মেলানো যায়", "প্রতিটি বোর্ড এমনভাবে সাজানো যে শেষ করা যায়। আটকে গেলে চাল ফেরত নিন বা বাকি টাইল শাফল করুন, নতুন সাজানো বোর্ডটিও শেষ করা যাবে।"),
        ("অফলাইনে খেলুন", "দৈনিক বোর্ডসহ সব বোর্ড ইন্টারনেট ছাড়াই চলে। ইন্টারনেট লাগে শুধু লিডারবোর্ড আর বন্ধুদের জন্য।"),
        ("হাতে সাজানো ২০টি নকশা", "ক্লাসিক, জীবজন্তু আর বিস্ময় খেলুন: পিরামিড, কচ্ছপ, দুর্গ, সেতু, কাঁকড়া, ড্রাগন, প্রজাপতি, বিড়াল এবং আরও অনেক। বোর্ড শেষ করে নতুন নকশা খুলুন, অথবা ছোট ভিডিও বা Jadewell Plus দিয়ে আগেই খুলে নিন।"),
        ("প্রতিদিন নতুন বোর্ড", "প্রতিদিন একটি মাহজং পাজল, সবার জন্য একই। শেষ করে স্ট্রিক বাড়ান আর নিজের সময় মিলিয়ে দেখুন।"),
        ("লিডারবোর্ড ও বন্ধু", "আজকের, সপ্তাহের আর বন্ধুদের লিডারবোর্ডে সময় মিলিয়ে দেখুন। ফ্রেন্ড কোড বা আমন্ত্রণ লিংক দিয়ে বন্ধু যোগ করুন।"),
        ("যখন চান, সাহায্য নিন", ["হিন্ট মেলানোর মতো একটি জোড়া দেখায়", "আনডু শেষ চালটি ফেরত নেয়", "শাফল বাকি টাইল আবার সাজায়", "প্রতিটি বোর্ডে তিনটি পর্যন্ত তারা জিতুন"]),
        ("চোখের জন্য আরামদায়ক", ["চাইলে টাইলের ছবি বড় করুন, বড়দের ও বয়স্কদের জন্য সহজ", "লাইট ও ডার্ক থিম", "অ্যানিমেশন কমানোর সুবিধা", "স্পষ্ট টাইল, বর্ণান্ধদের জন্যও উপযোগী", "ফোন ও ট্যাবলেটের জন্য, ১৫টি ভাষায়"]),
        "সাইন আপ ছাড়াই অতিথি হিসেবে খেলুন। নাম আর লিডারবোর্ডের ফল রাখতে চাইলে Google, Apple বা ইমেইল দিয়ে সাইন ইন করুন।",
        "Jadewell বিজ্ঞাপনসহ বিনামূল্যে খেলা যায়। একবারের কেনাকাটা, কোনো সাবস্ক্রিপশন নেই: বিজ্ঞাপন সরান কিনলে নিজে থেকে আসা বিজ্ঞাপন বন্ধ হয়, আর Jadewell Plus-এ হিন্ট, শাফল, নতুন নকশা ও স্ট্রিক বাঁচানোও ভিডিও না দেখেই পাবেন।",
    ),
    "ja-JP": (
        "麻雀ソリティアパズル: Jadewell",
        "鯉が泳ぐ静かな庭で楽しむ麻雀牌パズル。オフラインで遊べて、牌の絵柄も大きくできます。",
        "Jadewellは、静かな鯉の庭でゆったり遊べる麻雀ソリティア（mahjong solitaire）です。同じ絵柄の取れる牌を2枚タップして取り、盤面を空にしましょう。",
        ("どの盤面も必ず解ける", "すべての配牌は最後まで解けるように作られています。行き詰まったら、一手戻すか残りの牌をシャッフル。シャッフル後の盤面もクリアできます。"),
        ("オフラインで遊べる", "デイリーを含むすべての盤面がインターネットなしで遊べます。通信が必要なのはランキングとフレンドだけです。"),
        ("手づくりの20レイアウト", "クラシック、いきもの、ワンダーの各章に、ピラミッド、亀、要塞、橋、カニ、龍、蝶、猫などを収録。盤面をクリアすると新しいレイアウトが開きます。短い動画やJadewell Plusで先に開くこともできます。"),
        ("毎日新しい盤面", "全員が同じ配牌で挑む、一日一回の麻雀パズル。クリアして連続記録を伸ばし、タイムを比べましょう。"),
        ("ランキングとフレンド", "今日、今週、フレンドのランキングでタイムを比べられます。フレンドコードや招待リンクでフレンドを追加できます。"),
        ("困ったときのお助け", ["ヒント：取れるペアを表示", "戻す：直前の一手を取り消し", "シャッフル：残りの牌を配り直し", "盤面ごとに最大3つの星を獲得"]),
        ("目にやさしい", ["牌の絵柄を大きくでき、大人やシニアの方にも見やすい", "ライトとダークのテーマ", "動きを減らす設定", "色の見え方に配慮した、はっきりした牌", "スマホとタブレット対応、15言語"]),
        "登録なしでゲストとして遊べます。名前やランキングの記録を残したい場合は、Google、Apple、メールでサインインしてください。",
        "Jadewellは広告付きで無料で遊べます。購入は買い切りで、定期購入はありません。「広告を削除」は自動で表示される広告を消し、Jadewell Plusならヒント、シャッフル、レイアウトの開放、連続記録の復活も動画なしで使えます。",
    ),
    "ko-KR": (
        "마작 솔리테어: Jadewell",
        "잉어가 노니는 고요한 정원의 클래식 마작 퍼즐. 오프라인으로 큰 패 그림까지 편하게 즐기세요.",
        "Jadewell은 고요한 잉어 정원에서 즐기는 편안한 마작 솔리테어(mahjong solitaire)입니다. 같은 그림의 열린 패 두 개를 눌러 없애고, 보드를 모두 비워 보세요.",
        ("모든 보드는 풀 수 있어요", "모든 배치는 끝까지 풀 수 있게 만들어져요. 막히면 한 수 되돌리거나 남은 패를 섞으세요. 섞은 뒤의 보드도 깰 수 있어요."),
        ("오프라인 플레이", "데일리를 포함한 모든 보드를 인터넷 없이 즐길 수 있어요. 연결은 랭킹과 친구 기능에만 필요해요."),
        ("직접 만든 20가지 배치", "클래식, 동물, 불가사의에서 피라미드, 거북이, 요새, 다리, 게, 용, 나비, 고양이 등을 만나 보세요. 보드를 깨면 새 배치가 열리고, 짧은 동영상이나 Jadewell Plus로 먼저 열 수도 있어요."),
        ("매일 새로운 보드", "모두가 같은 배치로 도전하는 하루 한 판 마작 퍼즐. 보드를 깨서 연속 기록을 늘리고 시간을 비교해 보세요."),
        ("랭킹과 친구", "오늘, 이번 주, 친구 랭킹에서 기록을 비교하세요. 친구 코드나 초대 링크로 친구를 추가할 수 있어요."),
        ("필요할 때 도움", ["힌트: 맞출 수 있는 쌍을 보여 줘요", "되돌리기: 마지막 한 수를 취소해요", "섞기: 남은 패를 다시 배치해요", "보드마다 별을 최대 세 개까지 모아요"]),
        ("눈이 편한 게임", ["패 그림을 크게 볼 수 있어 어른과 어르신도 편해요", "라이트 및 다크 테마", "동작 줄이기 설정", "색각 이상을 고려한 또렷한 패", "휴대전화와 태블릿 지원, 15개 언어"]),
        "가입 없이 게스트로 플레이하세요. 이름과 랭킹 기록을 보관하려면 Google, Apple 또는 이메일로 로그인하세요.",
        "Jadewell은 광고와 함께 무료로 즐길 수 있어요. 구독 없는 일회성 구매: 광고 제거는 저절로 나오는 광고를 없애고, Jadewell Plus는 힌트, 섞기, 배치 열기, 연속 기록 복구까지 동영상 없이 제공해요.",
    ),
}

# "No ads" alone would be false: ads can show after a cleared board and when the
# player comes back to the app (docs/ADS.md). None ever shows on a board.
NO_ADS = {
    "en-US": ("NO ADS WHILE YOU PLAY A BOARD", "Nothing interrupts a board. Ads can only appear between boards or when you come back to the app, and videos for extras are always your choice."),
    "es-419": ("SIN ANUNCIOS MIENTRAS JUEGAS UN TABLERO", "Nada interrumpe la partida. Los anuncios solo pueden salir entre tableros o al volver a la app, y los videos para obtener ayudas siempre los eliges tú."),
    "pt-BR": ("SEM ANÚNCIOS DURANTE O TABULEIRO", "Nada interrompe a partida. Os anúncios só podem aparecer entre um tabuleiro e outro ou quando você volta ao app, e os vídeos para ganhar extras são sempre escolha sua."),
    "de-DE": ("KEINE WERBUNG, WÄHREND DU EIN BRETT SPIELST", "Nichts unterbricht dein Brett. Werbung kann nur zwischen den Brettern erscheinen oder wenn du zur App zurückkehrst, und Videos für Extras startest nur du selbst."),
    "fr-FR": ("PAS DE PUB PENDANT UN PLATEAU", "Rien n’interrompt votre partie. Une publicité ne peut apparaître qu’entre deux plateaux ou à votre retour dans l’appli, et les vidéos pour obtenir des bonus restent toujours votre choix."),
    "it-IT": ("NIENTE PUBBLICITÀ MENTRE GIOCHI UN TABELLONE", "Nulla interrompe la partita. Gli annunci possono comparire solo tra un tabellone e l’altro o quando torni nell’app, e i video per ottenere extra li scegli sempre tu."),
    "id": ("TANPA IKLAN SAAT MEMAINKAN PAPAN", "Tidak ada yang menyela permainanmu. Iklan hanya bisa muncul di antara papan atau saat kamu kembali ke aplikasi, dan video untuk bonus selalu pilihanmu sendiri."),
    "pl-PL": ("BEZ REKLAM W TRAKCIE UKŁADANIA PLANSZY", "Nic nie przerywa gry na planszy. Reklamy mogą pojawić się tylko między planszami lub po powrocie do aplikacji, a filmy za dodatki włączasz wyłącznie z własnego wyboru."),
    "tr-TR": ("TAHTA OYNARKEN REKLAM YOK", "Hiçbir şey tahtanı bölmez. Reklamlar yalnızca tahtalar arasında ya da uygulamaya döndüğünde çıkabilir; ekstralar için video izlemek ise her zaman senin seçimin."),
    "ru-RU": ("БЕЗ РЕКЛАМЫ ВО ВРЕМЯ РАСКЛАДА", "Ничто не прерывает игру. Реклама может появиться только между раскладами или при возвращении в приложение, а видео за бонусы вы включаете только сами."),
    "ar": ("بدون إعلانات أثناء لعب اللوحة", "لا شيء يقاطع لعبك. قد تظهر الإعلانات فقط بين اللوحات أو عند عودتك إلى التطبيق، أما فيديوهات المكافآت فهي دائمًا باختيارك."),
    "hi-IN": ("बोर्ड खेलते समय कोई विज्ञापन नहीं", "खेल के बीच कुछ नहीं आता। विज्ञापन सिर्फ़ दो बोर्ड के बीच या ऐप में लौटने पर आ सकते हैं, और इनाम वाले वीडियो देखना हमेशा आपकी मर्ज़ी है।"),
    "bn-BD": ("বোর্ড খেলার সময় কোনো বিজ্ঞাপন নেই", "খেলার মাঝে কিছুই বাধা দেয় না। বিজ্ঞাপন আসতে পারে শুধু দুই বোর্ডের মাঝে বা অ্যাপে ফিরে এলে, আর পুরস্কারের ভিডিও দেখা সবসময় আপনার ইচ্ছা।"),
    "ja-JP": ("盤面のプレイ中は広告なし", "プレイの途中で広告が割り込むことはありません。広告が出るのは盤面と盤面の間か、アプリに戻ったときだけ。特典の動画を見るかどうかはいつでも自由です。"),
    "ko-KR": ("보드를 푸는 동안 광고 없음", "플레이 도중에는 광고가 끼어들지 않아요. 광고는 보드와 보드 사이나 앱으로 돌아왔을 때만 나올 수 있고, 보상 동영상은 언제나 직접 선택해요."),
}

# Spain: the same text with the local words.
SPAIN = [("video corto", "vídeo corto"), ("ver videos", "ver vídeos"), ("los videos", "los vídeos"), ("Agrega amigos", "Añade amigos"), ("teléfonos y tablets", "móviles y tablets")]


def full(t, no_ads):
    parts = [t[2]]
    for heading, body in (*t[3:5], no_ads, *t[5:10]):
        parts.append(heading + "\n" + (body if isinstance(body, str) else "\n".join(f"- {b}" for b in body)))
    return "\n\n".join([*parts, t[10], t[11]])


listing = {k: {"title": t[0], "short": t[1], "full": full(t, NO_ADS[k])} for k, t in TEXTS.items()}
spain = dict(listing["es-419"])
for a, b in SPAIN:
    assert a in spain["full"], a
    spain["full"] = spain["full"].replace(a, b)
listing["es-ES"] = spain

bad = 0
for k, t in listing.items():
    sizes = len(t["title"]), len(t["short"]), len(t["full"])
    over = [n for n, size, limit in zip(("title", "short", "full"), sizes, (30, 80, 4000)) if size > limit]
    bad += len(over)
    print(k, *sizes, "TOO LONG: " + ", ".join(over) if over else "")
if bad:
    raise SystemExit(1)
OUT.write_text(json.dumps(listing, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
