# POS Suriname — SaaS + offline-first POS

- `backend/` NestJS + PostgreSQL: tenants, abonnementen, apparaten, licentietokens (RS256), verkoop-sync
- `admin/` Next.js beheerportaal (inloggen met `ADMIN_EMAIL`/`ADMIN_PASSWORD`): klanten, plannen, abonnement verlengen/blokkeren
- `pos_app/` Flutter (Windows .exe + Android .apk): offline licentiecontrole, kassa met lokale SQLite (producten, winkelmand, contant afrekenen) en automatische sync (elke 2 min en na elke verkoop; lange druk op een product = verwijderen)
- `docker-compose.yml` voor Coolify

## Deploy op Coolify
1. New Resource → Docker Compose → deze repo.
2. Zet de variabelen uit `.env.example` in Coolify (Environment Variables).
3. Geef service `backend` een domein (poort 3000), bv. `api.jouwdomein.sr`, en service `admin` (poort 3001), bv. `admin.jouwdomein.sr`.
4. Sleutelpaar genereren (PowerShell/OpenSSL):
   `openssl genpkey -algorithm RSA -out priv.pem -pkeyopt rsa_keygen_bits:2048`
   `openssl rsa -in priv.pem -pubout -out pub.pem`
   Plak de PEM in de variabelen met `\n` i.p.v. regeleinden.

## API
- `POST /auth/login` → `{accessToken}`
- `POST /admin/tenants`, `GET /admin/tenants`, `PATCH /admin/tenants/:id/subscription` (admin)
- `POST /license/activate` `{deviceId,name}` → licentietoken (max 7 dagen offline, +3 dagen respijt)
- `GET /license/public-key`
- `POST /sync/sales` (idempotent op verkoop-UUID)

## Flutter
```
cd pos_app
flutter create . --platforms=windows,android
flutter run -d windows --dart-define=API_URL=https://api.jouwdomein.sr
flutter build windows   # .exe
flutter build apk       # .apk
```

## Bonprinter & barcode
- **Barcode**: een USB/Bluetooth-scanner die als toetsenbord werkt, scant in het veld bovenaan; de barcode van een product vul je in bij "Nieuw product".
- **Printer** (knop 🖨 in de kassa, ESC/POS, 58/80 mm, optioneel kassalade): netwerkprinter via IP (poort 9100), Windows USB-printer via *delen* (printernaam), of Bluetooth op Android. Na het opslaan wordt een testbon geprint.
- Android Bluetooth: na `flutter create` voeg in `android/app/src/main/AndroidManifest.xml` de rechten `BLUETOOTH`, `BLUETOOTH_ADMIN`, `BLUETOOTH_CONNECT` en `BLUETOOTH_SCAN` toe, en koppel de printer eerst in de Android-instellingen.

## Volgende stappen
Voorraad, rapporten, andere betaalmethoden, camera-barcodescan.
