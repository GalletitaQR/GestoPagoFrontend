# GestoPago PWA

Flutter client for the trial Spring Boot backend. This folder is a sibling of the backend project.

## Run locally

```powershell
flutter pub get
flutter run -d chrome --web-port=3000
```

The app always starts on `/login`. Choose **Crear una cuenta nueva** to register; the registration form posts to the existing `POST /clientes` endpoint. After signup, sign in and enroll Google Authenticator with the current QR code. The app keeps the access token in memory only, and uses the existing API for product catalog, purchase PIN, purchase, and successful transaction history.

Registration is split into five validated steps. Text fields validate individually when they lose focus, and **Continuar** validates only the current step. In step 1, the CURP is checked against the backend before continuing; in step 2, the email format and availability are checked. The country list is bundled locally and refreshed from CountriesNow, so it remains available offline; postal codes are looked up through Zippopotam.us. After a successful lookup, state, municipality and colonia are locked; CP 37800 returns multiple localities, which are joined into the colonia field (up to 2000 characters), and CP 37810 is mapped to the municipality Dolores Hidalgo. Changing the country or postal code unlocks those fields for the next lookup. The generated CURP is a suggestion based on entered identity data; the first 10 CURP characters populate the RFC and the homoclave remains editable. RENAPO assigns the official homoclave, so verify/correct these values before submitting. Mexican nationality is automatically locked when a Mexican state code is present in the CURP, and the address-country selector is fixed to Mexico in that case.

Monthly income is selected from a fixed catalog of approximate amounts. A rejected payment response includes the provider's reason, the selected product's catalog note, and the UPC used for the operation.

The catalog's sync action calls the authenticated `POST /api/gestopago/sync` endpoint, which imports and persists the provider's catalog in PostgreSQL. It asks for confirmation because the provider limits catalog queries; the refresh action only reloads products already stored in the database.

In VS Code, use the **GestoPago PWA (Chrome, puerto 3000)** launch configuration to start the web app on the same port with F5.

The backend URL is not shown in the login screen. The web development default API origin is `http://localhost:8080`; Android emulator uses `http://10.0.2.2:8080`. To use another origin, pass it at launch/build time with `--dart-define=API_BASE_URL=https://api.example.com`. For a physical phone in local development, use the computer's private LAN IP, for example:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8080
```

The app only allows plain HTTP for local/private development addresses; deployed API origins must use HTTPS.

The backend permits local `localhost` and `127.0.0.1` PWA origins on any development port. Set the exact public PWA origin in `APP_CORS_ALLOWED_ORIGINS` for production. Do not use wildcard origins with credentials.

## Build targets

```powershell
flutter build web
flutter build apk --release
```

The web build is installable (standalone display and app icons). Production deployments must serve the PWA and backend over HTTPS.
