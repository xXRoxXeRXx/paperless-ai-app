# Privacy Policy / Datenschutzerklärung

**App:** Paperless-AI Mobile App (`io.github.xxroxxerxx.paperless_ai`)  
**Repository:** https://github.com/xXRoxXeRXx/paperless-ai-app  
**Last updated / Stand:** 2026-12-26

---

## English

### 1. Overview
Paperless-AI Mobile App is an independent, open-source community client for self-hosted [Paperless-AI](https://github.com/clusterzx/paperless-ai) and [Paperless-ngx](https://github.com/paperless-ngx/paperless-ngx) instances.

**The developer does not collect, receive, store, sell, or share any personal data.** The app contains no advertisements, no analytics, no telemetry of its own, and no crash-reporting SDKs. On Android, Google's document scanner sends technical usage data to Google (see section 4).

### 2. Network Communication
The app sends your data only to servers you choose. The developer does not operate any backend servers for this app and never receives your credentials, documents, or usage data.

- **Your instances:** The app talks to the Paperless-AI and Paperless-ngx instances you sign in to, including any reverse proxy you run in front of them. When you sign in to Paperless-AI, the app also sends your device's model name, which names the API key issued to the app.
- **Encryption:** Connections use HTTPS. Unencrypted HTTP is used only if you turn on "Allow local HTTP" and enter an `http://` address, and then only to addresses in your home network or a VPN. Your credentials and documents then travel unencrypted on that connection. The app marks such an account as "Unencrypted (HTTP)".
- **Single sign-on:** If you use single sign-on, you sign in through your system browser at the identity provider set up for your instance. For Paperless-ngx, the app itself also contacts that identity provider over HTTPS, only during sign-in. The identity provider's own privacy policy applies there.
- **Proxy Headers and Client Certificate:** If you set them up, they are sent or presented only to the instance they belong to, never to an identity provider.
- **Links and sharing:** Links you open (for example to GitHub) open outside the app. Files, links, and logs you share go to the app you choose.

### 3. Data Stored Locally on Your Device
To provide its functionality, the app stores the following data locally on your device:
- **Account & authentication data:** Server URL(s), account metadata, API keys or API tokens, and, if you set them up, Proxy Headers and the Client Certificate with its password. They are kept in the platform's secure storage (Android Keystore / iOS Keychain). The password of your account is used only during sign-in and is never saved.
- **App data:** Pinned documents, cached thumbnails and recently opened documents, recent searches, AI chat history, the upload queue with copies of the files still to be uploaded, page edits your server is still processing, files other apps are saving into the archive until they are uploaded, your settings, including those for reminders, and, to choose when to ask for a review, how many files you uploaded, on how many days you used the app, and when it last asked. They are kept in app-private storage.
- **Watched Folders (Android):** The folders you added and their settings, the paths, sizes, modification times, and checksums (SHA-256) of the files in them, and a record of the checksums of files already handled, so that no file is uploaded twice. The record contains no file contents.
- **App logs:** Up to 500 diagnostic entries about errors and app events, without credentials or document contents. They leave your device only if you copy or share them yourself.

Android cloud backup is disabled (`allowBackup="false"`). On iOS, a device backup can include settings, recent searches, and the list of pending uploads; chat history, pinned documents, files waiting for upload, and app logs are excluded.

### 4. Device Permissions & System Services
- **Internet & network state:** Used for the connections described in section 2, and to tell whether you are on Wi-Fi or mobile data, so that Watched Folders follow your network setting.
- **Camera / Document Scanner:** Used only when you initiate a scan. Scanned pages are only uploaded when you choose to upload them to your instance. On Android, scanning uses Google's ML Kit Document Scanner via Google Play Services. The pages are processed on your device and are not sent to Google. However, Google states that ML Kit sends it technical data about its use, such as device and app information, performance metrics, and error codes ([details from Google](https://developers.google.com/ml-kit/android-data-disclosure)). The developer has no access to this data.
- **Biometrics:** Used solely for the optional app lock via the operating system's authentication prompt. The app never has access to biometric data.
- **Notifications:** Used for local reminders of upcoming dates and, on Android, for the upload progress of Watched Folders and for problems with them, such as failed uploads, and when a file you changed in another app was saved as a new document. Notifications can contain names of documents, files, or folders; while the app lock is on, they do not. No remote push notification servers are used.
- **Store review:** If you installed the app from Google Play or the App Store, it may ask the store's own review prompt to appear. The prompt belongs to Google or Apple; what you enter there goes to them under their privacy policy. The app does not learn whether you left a review.
- **Background work & device boot (Android):** Used to restore reminders after a restart and to check Watched Folders for new files, about every 15 minutes while you have any.
- **File access & Share intake:** The app accesses files or images that you explicitly pick, share to it, or open with it.
- **File picker (Android):** The archives of your accounts appear as locations in Android's file picker. Another app gets access only to a document you pick there or a file you save there, and can keep that access until the document is deleted or you sign out of the account. A document you pick is loaded from your instance and passed to that app; what you save or change there is sent to your instance. While the app lock is on, browsing the archive there asks for your screen lock.
- **Files app (iOS 16 or later):** The archives of your accounts appear as locations in the Files app and in other apps' file pickers, except for accounts over HTTP. What you open there is loaded from your instance; what you save, change, rename or delete there is sent to it. iOS itself keeps the names of the folders and documents it has shown, and copies of files you opened, saved, or pinned, on your device, and can make the names searchable on it. Other apps get access to the documents you pick there. While the app lock is on, there are no such locations and iOS keeps no copies.
- **Watched Folders (Android, optional):** If you add a Watched Folder, the app reads that folder and its subfolders, also in the background while the app is closed, and uploads new files automatically to the instance of the account the folder belongs to. Files already in the folder are uploaded only if you agree when adding it. If you turn on the device tag, the documents are also tagged with your device's name, which you can edit. The app has access only to folders you select, and you can pause or remove them at any time in the settings.

### 5. Data Deletion
- Signing out of an account removes its credentials (including Proxy Headers and the Client Certificate) and its data from the device: chat history, recent searches, pinned and cached documents, the upload queue, its location in the iOS Files app with the copies kept there, and its Watched Folders with their records. The original files in those folders stay. Signing out of the last account also deletes the app logs.
- Removing a Watched Folder ends the app's access to it, unless another account on the device still uses it. The record of checksums is kept until you sign out of the account.
- Uninstalling the app deletes its locally stored data. On iOS, the system can keep Keychain entries after an uninstall; the app deletes them when it is first started after being installed again.
- Data stored on your self-hosted server is managed solely by you or the server's administrator.

### 6. Contact
If you have questions about this privacy policy, please open an issue on GitHub:  
https://github.com/xXRoxXeRXx/paperless-ai-app/issues

---

## Deutsch

### 1. Überblick
Die Paperless-AI Mobile App ist ein unabhängiger, quelloffener Community-Client für selbst gehostete [Paperless-AI](https://github.com/clusterzx/paperless-ai)- und [Paperless-ngx](https://github.com/paperless-ngx/paperless-ngx)-Instanzen.

**Der Entwickler erhebt, empfängt, speichert, verkauft oder teilt keinerlei personenbezogene Daten.** Die App enthält keine Werbung, keine Analyse-Tools, keine eigene Telemetrie und keine Crash-Tracking-SDKs. Unter Android sendet der Dokumenten-Scanner von Google technische Nutzungsdaten an Google (siehe Abschnitt 4).

### 2. Netzwerkkommunikation
Die App sendet deine Daten nur an Server, die du selbst festlegst. Der Entwickler betreibt keine eigenen Server für diese App und erhält niemals Zugriff auf deine Zugangsdaten, Dokumente oder Nutzungsdaten.

- **Deine Instanzen:** Die App kommuniziert mit den Paperless-AI- und Paperless-ngx-Instanzen, bei denen du dich anmeldest, einschließlich eines von dir vorgeschalteten Reverse Proxys. Bei der Anmeldung an Paperless-AI sendet die App auch die Modellbezeichnung deines Geräts, nach der der für die App ausgestellte API-Schlüssel benannt wird.
- **Verschlüsselung:** Verbindungen laufen über HTTPS. Unverschlüsseltes HTTP wird nur verwendet, wenn du „Lokales HTTP erlauben“ einschaltest und eine `http://`-Adresse eingibst, und dann nur zu Adressen in deinem Heimnetz oder einem VPN. Zugangsdaten und Dokumente werden auf dieser Verbindung unverschlüsselt übertragen. Die App kennzeichnet ein solches Konto als „Unverschlüsselt (HTTP)“.
- **Single Sign-on:** Wenn du Single Sign-on nutzt, meldest du dich im Systembrowser bei dem Identitätsanbieter an, der für deine Instanz eingerichtet ist. Bei Paperless-ngx kontaktiert auch die App selbst diesen Anbieter über HTTPS, und zwar nur während der Anmeldung. Dort gilt die Datenschutzerklärung des Identitätsanbieters.
- **Proxy-Header und Client-Zertifikat:** Falls du sie einrichtest, werden sie nur gegenüber der zugehörigen Instanz verwendet, niemals gegenüber einem Identitätsanbieter.
- **Links und Teilen:** Links, die du öffnest (zum Beispiel zu GitHub), öffnen sich außerhalb der App. Dateien, Links und Protokolle, die du teilst, gehen an die von dir gewählte App.

### 3. Lokal auf dem Gerät gespeicherte Daten
Für den Betrieb speichert die App folgende Daten lokal auf deinem Gerät:
- **Konto- & Zugangsdaten:** Server-URL(s), Kontodaten, API-Schlüssel oder API-Token und, falls eingerichtet, Proxy-Header sowie das Client-Zertifikat mit seinem Passwort. Sie liegen im geschützten Systemspeicher (Android Keystore / iOS Keychain). Das Passwort deines Kontos wird nur für die Anmeldung verwendet und niemals gespeichert.
- **App-Daten:** Angeheftete Dokumente, zwischengespeicherte Vorschaubilder und zuletzt geöffnete Dokumente, letzte Suchen, KI-Chatverlauf, die Upload-Warteschlange mit Kopien der noch hochzuladenden Dateien, Seitenbearbeitungen, die dein Server noch verarbeitet, Dateien, die andere Apps gerade im Archiv speichern, bis sie hochgeladen sind, deine Einstellungen, auch die für Erinnerungen, und, um den Zeitpunkt für die Bitte um eine Bewertung zu wählen, wie viele Dateien du hochgeladen hast, an wie vielen Tagen du die App genutzt hast und wann sie zuletzt gefragt hat. Sie liegen im privaten App-Speicher.
- **Überwachte Ordner (Android):** Die von dir hinzugefügten Ordner und ihre Einstellungen, Pfade, Größen, Änderungszeiten und Prüfsummen (SHA-256) der Dateien darin sowie ein Verzeichnis der Prüfsummen bereits behandelter Dateien, damit keine Datei doppelt hochgeladen wird. Das Verzeichnis enthält keine Dateiinhalte.
- **App-Protokolle:** Bis zu 500 Diagnoseeinträge zu Fehlern und App-Ereignissen, ohne Zugangsdaten oder Dokumentinhalte. Sie verlassen dein Gerät nur, wenn du sie selbst kopierst oder teilst.

Android-Cloud-Backups sind deaktiviert (`allowBackup="false"`). Unter iOS kann ein Gerätebackup Einstellungen, letzte Suchen und die Liste ausstehender Uploads enthalten; Chatverlauf, angeheftete Dokumente, auf den Upload wartende Dateien und App-Protokolle sind ausgenommen.

### 4. Berechtigungen & Systemfunktionen
- **Internetzugang & Netzwerkstatus:** Für die in Abschnitt 2 beschriebenen Verbindungen und um zu erkennen, ob du WLAN oder mobile Daten nutzt, damit überwachte Ordner deine Netzwerkeinstellung einhalten.
- **Kamera / Dokumenten-Scanner:** Wird nur genutzt, wenn du aktiv einen Scan startest. Gescannte Seiten werden erst hochgeladen, wenn du den Upload an deine Instanz auslöst. Unter Android kommt der ML Kit Document Scanner der Google Play-Dienste zum Einsatz. Die Seiten werden auf deinem Gerät verarbeitet und nicht an Google gesendet. Laut Google übermittelt ML Kit jedoch technische Daten zu seiner Nutzung an Google, etwa Geräte- und App-Informationen, Leistungswerte und Fehlercodes ([Angaben von Google](https://developers.google.com/ml-kit/android-data-disclosure)). Der Entwickler hat keinen Zugriff auf diese Daten.
- **Biometrie:** Ausschließlich für die optionale App-Sperre über die Systemabfrage. Die App erhält keinen Zugriff auf biometrische Daten.
- **Benachrichtigungen:** Für lokale Erinnerungen an anstehende Termine und Fristen sowie unter Android für den Upload-Fortschritt überwachter Ordner und für Probleme damit, etwa fehlgeschlagene Uploads, sowie wenn eine in einer anderen App geänderte Datei als neues Dokument gespeichert wurde. Benachrichtigungen können Namen von Dokumenten, Dateien oder Ordnern enthalten, bei eingeschalteter App-Sperre jedoch nicht. Es werden keine Push-Server verwendet.
- **Bewertung im Store:** Wenn du die App über Google Play oder den App Store installiert hast, kann sie den Bewertungsdialog des Stores anfordern. Der Dialog gehört zu Google oder Apple; was du dort eingibst, geht nach deren Datenschutzerklärung an sie. Die App erfährt nicht, ob du eine Bewertung abgegeben hast.
- **Hintergrundarbeit & Gerätestart (Android):** Um Erinnerungen nach einem Neustart wiederherzustellen und überwachte Ordner auf neue Dateien zu prüfen, etwa alle 15 Minuten, solange du welche eingerichtet hast.
- **Dateizugriff & Teilen-Menü:** Die App greift auf Dateien oder Bilder zu, die du aktiv auswählst, über das Teilen-Menü an sie übergibst oder mit ihr öffnest.
- **Dateiauswahl (Android):** Die Archive deiner Konten erscheinen als Speicherorte in der Dateiauswahl von Android. Eine andere App erhält nur Zugriff auf ein Dokument, das du dort auswählst, oder eine Datei, die du dort speicherst, und kann ihn behalten, bis das Dokument gelöscht wird oder du dich vom Konto abmeldest. Ein ausgewähltes Dokument wird von deiner Instanz geladen und an diese App übergeben; was du dort speicherst oder änderst, wird an deine Instanz gesendet. Bei eingeschalteter App-Sperre fragt das Durchsuchen des Archivs dort nach deiner Displaysperre.
- **Dateien-App (ab iOS 16):** Die Archive deiner Konten erscheinen als Speicherorte in der Dateien-App und in der Dateiauswahl anderer Apps, außer bei Konten über HTTP. Was du dort öffnest, wird von deiner Instanz geladen; was du dort sicherst, änderst, umbenennst oder löschst, wird an sie gesendet. iOS selbst behält die Namen der angezeigten Ordner und Dokumente sowie Kopien der Dateien, die du geöffnet, gesichert oder angeheftet hast, auf deinem Gerät und kann die Namen dort durchsuchbar machen. Andere Apps erhalten Zugriff auf die Dokumente, die du dort auswählst. Bei eingeschalteter App-Sperre gibt es diese Speicherorte nicht, und iOS behält keine Kopien.
- **Überwachte Ordner (Android, optional):** Wenn du einen überwachten Ordner hinzufügst, liest die App diesen Ordner und seine Unterordner, auch im Hintergrund bei geschlossener App, und lädt neue Dateien automatisch auf die Instanz des zugehörigen Kontos hoch. Dateien, die bereits im Ordner liegen, werden nur hochgeladen, wenn du dem beim Hinzufügen zustimmst. Wenn du das Geräte-Tag einschaltest, werden die Dokumente zusätzlich mit dem Namen deines Geräts getaggt, den du anpassen kannst. Die App hat nur Zugriff auf Ordner, die du auswählst, und du kannst sie jederzeit in den Einstellungen pausieren oder entfernen.

### 5. Löschung von Daten
- Beim Abmelden eines Kontos werden seine Zugangsdaten (einschließlich Proxy-Headern und Client-Zertifikat) und seine Daten vom Gerät gelöscht: Chatverlauf, letzte Suchen, angeheftete und zwischengespeicherte Dokumente, die Upload-Warteschlange, der Speicherort in der Dateien-App von iOS mit den dortigen Kopien und die überwachten Ordner mit ihren Verzeichnissen. Die Originaldateien in diesen Ordnern bleiben erhalten. Beim Abmelden des letzten Kontos werden auch die App-Protokolle gelöscht.
- Wenn du einen überwachten Ordner entfernst, endet der Zugriff der App darauf, sofern ihn kein anderes Konto auf dem Gerät noch nutzt. Das Verzeichnis der Prüfsummen bleibt bis zum Abmelden des Kontos erhalten.
- Durch Deinstallieren der App werden ihre lokal gespeicherten Daten entfernt. Unter iOS kann das System Keychain-Einträge nach der Deinstallation behalten; die App löscht sie beim ersten Start nach einer erneuten Installation.
- Für Daten auf deinem selbst gehosteten Server bist allein du oder dessen Administrator verantwortlich.

### 6. Kontakt
Bei Fragen zu dieser Datenschutzerklärung kannst du ein Issue auf GitHub erstellen:  
https://github.com/xXRoxXeRXx/paperless-ai-app/issues
