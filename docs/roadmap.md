# Sledeći koraci razvoja

Plan je ažuriran 17. decembra 2026. Brojevi prate prvobitni spisak od 30 predloga. Redosled rada ispod prati zavisnosti između zadataka.

**Prvo uraditi korak 27.** Jedan test od preuzimanja ZIP-a do upisa u PostgreSQL proverio bi da li svi delovi generatora rade zajedno. Taj test treba da bude osnova za bezbedno menjanje već generisanih projekata.

## Šta je već dostupno

| Koraci | Mogućnosti i ograničenja |
| --- | --- |
| 1–2 | Editor čuva do 50 izmena šeme za Undo/Redo. U lokalnoj bazi pregledača ostaje do 20 nacrta po imenu projekta. Za prenos na drugi računar izvezite JSON. |
| 3–5 | Dizajner podržava UUID, datum, vremensku oznaku, JSON objekat, niz i enum. Veze koriste spoljne identifikatore, a veze više-prema-više koriste spojnu tabelu. Jedinstvenost važi unutar jednog klijenta. |
| 6–7 | SQL uvoz prepoznaje jednostavne CREATE TABLE naredbe sa osnovnim tipovima i direktnim referencama. OpenAPI 3 uvoz prenosi modele, deo ograničenja i ugnježdene objekte. Pregledajte rezultat pre generisanja. Ciklične veze i proizvoljne operacije nisu podržane. |
| 8 | Simulator čuva probne odgovore u memoriji kartice. Za proveru dozvola, validacije i upisa potrebno je pokrenuti API. |
| 9–11 | Posle pokretanja `bundle exec bin/design`, modeli su dostupni u odeljku System admin panela i u generisanom Vue 3 projektu u `frontend/`. Komanda `bundle exec bin/demo-data 5` ispisuje pet primera po modelu u JSONL formatu bez upisa u bazu. |
| 30 | `bin/disk-budget` prikazuje stanje lokalnog Docker keša ispod praga od 16 GiB. Opcija `--apply` čisti neiskorišćeni keš stariji od 24 sata. Oslobođeni prostor zavisi od slojeva koje slike i dalje koriste. |

## Prva etapa — pouzdan generator

| Korak | Zadatak | Kako proveriti rezultat |
| --- | --- | --- |
| 27 | Povezati test pregledača sa privremenom PostgreSQL bazom. | Uvesti autore i knjige, preuzeti ZIP, inicijalizovati profil, generisati kod i pokrenuti migracije. Proveriti uspešan upis, nepostojećeg autora, nedozvoljen pristup drugog klijenta i odbijanje zastarele verzije. |
| 15 | Dodati pregled promena pre ponovnog generisanja. | Prikazati dodate i izmenjene fajlove, prepoznati ručne izmene i prekinuti upis kod konflikta. Ponovljen poziv bez izmena treba da daje prazan rezultat. |
| 14 | Generisati migracije poređenjem prethodne i nove šeme. | Probati dodavanje polja i indeksa na popunjenoj bazi, pa vraćanje migracije. Preimenovanje i brisanje zahtevaju eksplicitnu odluku. |
| 28 | Proširiti probnu nadogradnju na svih osam preseta i njihove slim varijante. | Posle nadogradnje proveriti lokalne izmene, privatnu konfiguraciju, izostavljene module i pokretanje aplikacije. |

## Druga etapa — pravila i podaci

- **12. Uloge i dozvole.** U editoru prikazati matricu modela i dozvoljenih radnji. Generisane dozvole proveravati kroz postojeći API i testirati pristup sa ključem bez traženog prava.
- **13. Poslovna pravila.** Uvesti poređenje polja i uslovno obavezne vrednosti. Ista pravila moraju važiti za kreiranje, delimičnu izmenu i grupni unos.
- **18. Složeni filteri.** Dodati grupe AND i OR sa dozvoljenim poljima i ograničenom dubinom. Proveriti da paginacija i grupisani rezultati koriste isti filter i klijenta.
- **19. Verzije događaja.** Razdvojiti verziju formata događaja od verzije zapisa. Pročitati starije događaje kroz testirane konverzije i sačuvati original.
- **20. Obnova projekcija.** Posle koraka 19 omogućiti ponovnu izgradnju sa kontrolnom tačkom po klijentu. Pre zamene uporediti zbirne vrednosti i potvrditi da se obrisani podaci ne vraćaju.
- **21. Spori upiti.** Grupisati merenja bez korisničkih vrednosti. Predloge indeksa proveriti na testnoj bazi i izmeriti uticaj na čitanje i upis.

## Treća etapa — integracije i produkcija

- **16. GraphQL.** Generisati operacije za izabrane modele kroz opcioni modul protocols. Proveriti dozvole, broj upita i ograničenje složenosti.
- **17. gRPC.** Iz istog modela generisati Protobuf definicije i servise. Sačuvati brojeve polja pri promeni šeme i testirati poziv na lokalnoj adresi.
- **26. SDK provere.** Kompajlirati ili proveriti sintaksu svih šest paketa u odgovarajućim okruženjima i izvršiti probni poziv svakog klijenta.
- **29. Spremnost za produkciju.** Uporediti primenjene migracije sa očekivanom verzijom za aktivne module. Posebno prikazati nedostupnu bazu, zaostalu migraciju i zastarelu potvrdu o oporavku.

## Četvrta etapa — opcioni AI alati

- **22. Generisanje šeme iz opisa.** Validirati izlaz istim pravilima kao ručni unos. Prikazati razliku i tražiti prihvatanje pre zamene šeme.
- **23. Asistent u builderu.** Povezati interfejs sa lokalnim ili sopstvenim serverskim posrednikom. Ključevi provajdera ostaju na serveru. Proveriti limite potrošnje po klijentu.
- **24. Analiza grešaka.** Pre slanja prikazati redigovani primer bez identifikatora, kredencijala i tela zahteva. Testirati sintetičkim logovima.
- **25. Pregled projekta.** Prikazati nalaze uz putanju fajla i predlog izmene. Izvršavanje predloženog koda ostaviti odvojeno od pregleda.

## Prateći poslovi

- Proširiti provere na Chromium, Firefox i WebKit. Meriti veličinu početnog JavaScript paketa i odložiti učitavanje retko korišćenih editora.
- Porediti API i generisane projekte sa poslednjim stabilnim izdanjem, uz zabeleženu početnu reviziju kada izdanje još ne postoji.
- Uz implementirane mogućnosti ažurirati srpski i engleski vodič. Dopuniti 100 postojećih projektnih uputstava do 120 kada se ustale novi postupci.

Za nastavak rada pogledati [proveru nadogradnje](upgrades.md), [operativni vodič](operations.md) i [test preuzimanja projekta](../spec/browser/builder.cjs).
