# Privacy Policy / Datenschutzerklärung

**App:** Paperless-AI Mobile App (`io.github.xxroxxerxx.paperless_ai`)  
**Repository:** https://github.com/xXRoxXeRXx/paperless-ai-app  
**Last updated / Stand:** 2026-12-03

---

## English

### 1. Overview
Paperless-AI Mobile App is an independent, open-source community client for self-hosted [Paperless-AI](https://github.com/clusterzx/paperless-ai) instances.

**We do not collect, transmit, store, sell, or share any personal data.** The app contains no advertisements, no analytics, no telemetry, and no crash-reporting SDKs.

### 2. Network Communication
All network requests go exclusively over HTTPS to the self-hosted Paperless-AI instance(s) configured by you. The developer does not operate any backend servers for this app and never receives your credentials, documents, or usage data.

### 3. Data Stored Locally on Your Device
To provide its functionality, the app stores the following data locally on your device:
- **Account & authentication data:** Your Paperless-AI server URL(s), account metadata, and personal API keys stored in the platform's secure storage (Android Keystore / iOS Keychain). Passwords are used only during sign-in and are never saved.
- **App data:** Offline pinned documents, local recent-search history, local AI chat history, pending upload queue files, page edits your server is still processing, and reminder preferences stored in app-private storage. Android cloud backup is disabled (`allowBackup="false"`).

### 4. Device Permissions & System Services
- **Internet access:** Used solely to communicate with your configured Paperless-AI instance over HTTPS.
- **Camera / Document Scanner:** Used only when you initiate a scan. On Android, scanning uses Google's on-device ML Kit Document Scanner via Google Play Services. Scanned pages are only uploaded when you choose to upload them to your Paperless-AI instance.
- **Biometrics:** Used solely for the optional app lock via the operating system's authentication prompt. The app never has access to biometric data.
- **Notifications & Device Boot:** Used only to schedule and restore local deadline reminders on your device. No remote push notification servers are used.
- **File access & Share intake:** The app only accesses files or images that you explicitly pick or share to it for uploading to your instance.

### 5. Data Deletion
- Signing out of an account removes its stored API key and local chat history from the device.
- Uninstalling the app deletes all locally stored app data.
- Data stored on your self-hosted Paperless-AI server is managed solely by you on your own server.

### 6. Contact
If you have questions about this privacy policy, please open an issue on GitHub:  
https://github.com/xXRoxXeRXx/paperless-ai-app/issues

---

## Deutsch

### 1. Überblick
Die Paperless-AI Mobile App ist ein unabhängiger, quelloffener Community-Client für selbst gehostete [Paperless-AI](https://github.com/clusterzx/paperless-ai)-Instanzen.

**Es werden keinerlei personenbezogene Daten durch den Entwickler erhoben, übertragen, gespeichert, verkauft oder an Dritte weitergegeben.** Die App enthält keine Werbung, keine Analyse-Tools, keine Telemetrie und keine Crash-Tracking-SDKs.

### 2. Netzwerkkommunikation
Sämtlicher Datenverkehr erfolgt ausschließlich verschlüsselt über HTTPS direkt zwischen deinem Gerät und der bzw. den von dir konfigurierten, selbst gehosteten Paperless-AI-Instanzen. Der Entwickler betreibt keine eigenen Server für diese App und erhält niemals Zugriff auf deine Zugangsdaten, Dokumente oder Nutzungsdaten.

### 3. Lokal auf dem Gerät gespeicherte Daten
Für den Betrieb speichert die App folgende Daten ausschließlich lokal auf deinem Gerät:
- **Konto- & Zugangsdaten:** Server-URL(s), Kontodaten und persönliche API-Schlüssel im geschützten Systemspeicher (Android Keystore / iOS Keychain). Passwörter werden nur für den Login verwendet und niemals gespeichert.
- **App-Daten:** Offline angepinnte Dokumente, lokaler Suchverlauf, lokaler KI-Chatverlauf, Upload-Warteschlange und Erinnerungs-Einstellungen im privaten App-Speicher. Android-Cloud-Backups sind deaktiviert (`allowBackup="false"`).

### 4. Berechtigungen & Systemfunktionen
- **Internetzugang:** Ausschließlich zur Verbindung mit deiner eigenen Paperless-AI-Instanz über HTTPS.
- **Kamera / Dokumenten-Scanner:** Wird nur genutzt, wenn du aktiv einen Scan startest. Unter Android kommt der lokale ML Kit Document Scanner der Google Play-Dienste zum Einsatz. Gescannte Seiten werden erst hochgeladen, wenn du den Upload an deine Instanz auslöst.
- **Biometrie:** Ausschließlich für die optionale App-Sperre über die Systemabfrage. Die App erhält keinen Zugriff auf biometrische Daten.
- **Benachrichtigungen & Gerätestart:** Ausschließlich für lokale Fristen-Erinnerungen direkt auf dem Gerät. Es werden keine Push-Server verwendet.
- **Dateizugriff & Teilen-Menü:** Die App verarbeitet nur Dateien oder Bilder, die du aktiv auswählst oder über das Teilen-Menü an die App übergibst.

### 5. Löschung von Daten
- Beim Abmelden eines Kontos werden der gespeicherte API-Schlüssel und der lokale Chatverlauf gelöscht.
- Durch Deinstallieren der App werden alle lokal gespeicherten App-Daten entfernt.
- Daten auf deiner selbst gehosteten Paperless-AI-Instanz liegen allein in deiner eigenen Verantwortung.

### 6. Kontakt
Bei Fragen zu dieser Datenschutzerklärung kannst du ein Issue auf GitHub erstellen:  
https://github.com/xXRoxXeRXx/paperless-ai-app/issues
