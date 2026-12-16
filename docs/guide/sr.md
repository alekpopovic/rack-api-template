# Rack API

[Moduli](./modules) · [API rute](./api) · [English](../)

## Prvi projekat

Pokreni instalirani CLI u praznom direktorijumu. Profil standard uključuje PostgreSQL i Sidekiq.

```sh
rack-api-template new primer --preset standard
cd primer
bin/module doctor
make up-db
curl --fail http://127.0.0.1:3000/health/ready
```

Posle instalacije modula portal i protocols, na lokalnom serveru otvori `/docs/console` za probu naloga i GraphQL upita. Produkcijske ključeve čuvaj izvan javnog interfejsa.

## Tok zahteva

```text
Pregledač → Rack → Kontroler → Validacija → Servis → Repozitorijum
               ↓                                           ↓
          Telemetrija                                 PostgreSQL
                                                           ↓
Webhook ← Sidekiq ← Redis                           outbox_events
```

Klijent poseduje zapise i grupne poslove. Tabela job_edges povezuje zavisne poslove, a delivery_attempts čuva istoriju isporuka događaja. Pokreni `bundle exec bin/db diagram` nad probnom bazom posle migracije za dijagram stvarne šeme.

## Postavljanje i oporavak

Pre migracije proveri Helm konfiguraciju komandom `make deploy-check` i testiraj rezervnu kopiju. Ako provera spremnosti padne, odvojeno proveri Redis i PostgreSQL. Provera života aplikacije ostaje nezavisna. Komanda `bin/ci-status` prikazuje GitHub provere za commit. Komanda `bin/recovery status` proverava starost poslednjeg uspešnog oporavka.
