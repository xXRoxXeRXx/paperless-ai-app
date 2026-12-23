# Translations

The app ships in ten languages, stored as ARB files in `lib/l10n/` with English (`app_en.arb`) as the template.

## Supported languages

| Language | ARB file | `@@locale` | iOS (`Info.plist`) | Android (`locales_config.xml`) | Address / register |
| --- | --- | --- | --- | --- | --- |
| English | `app_en.arb` | `en` | `en` | `en` | Neutral ("you") |
| German | `app_de.arb` | `de` | `de` | `de` | Informal ("du") |
| French | `app_fr.arb` | `fr` | `fr` | `fr` | Formal ("vous") |
| Spanish | `app_es.arb` | `es` | `es` | `es` | Informal ("tú") |
| Italian | `app_it.arb` | `it` | `it` | `it` | Informal ("tu") |
| Dutch | `app_nl.arb` | `nl` | `nl` | `nl` | Informal ("je") |
| Polish | `app_pl.arb` | `pl` | `pl` | `pl` | Neutral/informal (imperative / "ty") |
| Portuguese (Brazil) | `app_pt.arb` (+ `app_pt_BR.arb` marker) | `pt` / `pt_BR` | `pt-BR` | `pt-BR` | Standard Brazilian ("você") |
| Chinese (Simplified) | `app_zh.arb` (+ `app_zh_Hans.arb` marker) | `zh` / `zh_Hans` | `zh-Hans` | `zh-Hans` | Neutral ("您" / direct imperatives) |
| Japanese | `app_ja.arb` | `ja` | `ja` | `ja` | Polite ("です/ます") |

Locale fallback rules (`resolveLocale` in `lib/app/app.dart`):
- Portuguese variants (`pt`, `pt-PT`, `pt-BR`, etc.) resolve to `pt_BR`.
- Simplified Chinese (`zh`, `zh-CN`, `zh-SG`, `zh-Hans`, `zh-Hans-*`) resolves to `zh_Hans`.
- Traditional Chinese (`zh-TW`, `zh-HK`, `zh-MO`, `zh-Hant`, `zh-Hant-*`) falls back to English until a Traditional Chinese translation is added.
- Any other unsupported locale falls back to English (`en`).

## Rules for contributors

1. **Update all ten language ARB files** (`app_en.arb`, `app_de.arb`, `app_fr.arb`, `app_es.arb`, `app_it.arb`, `app_nl.arb`, `app_pl.arb`, `app_pt.arb`, `app_zh.arb`, `app_ja.arb`) whenever you add, rename, or change a user-visible string. English (`app_en.arb`) is the template and holds `@` descriptions and placeholder metadata; the other nine files hold only `"@@locale"` and the message keys. Leave the empty `app_pt_BR.arb` and `app_zh_Hans.arb` marker files untouched (they inherit all strings from `app_pt.arb` and `app_zh.arb` for Flutter `gen-l10n`).
2. **Use the terminology table below** so domain terms from [GLOSSARY.md](../GLOSSARY.md) stay consistent across every screen.
3. **Never translate brand names**: keep `Paperless-AI` and `Paperless-ngx` as-is.
4. **Preserve placeholders and ICU syntax**: keep `{placeholder}` names unchanged, and provide all required plural categories:
   - English, German, Spanish, Italian, Dutch, Portuguese (Brazil): `one`, `other`
   - French: `one`, `other` (with `=0` where appropriate)
   - Polish: `one`, `few`, `many`, `other`
   - Chinese (Simplified), Japanese: `other`
5. **Follow platform UI conventions and sentence case** for labels, buttons, and headings. English copy also follows the [capitalisation rule](#capitalisation-in-english-ui-copy) below.
6. **Verify locally**: run `flutter pub get` (checks `untranslated-messages-file` in `l10n.yaml`) and `flutter test` (runs the ARB consistency test over all `lib/l10n/app_*.arb` files, which also fails on keys that nothing in `lib/` uses).

## Capitalisation in English UI copy

[GLOSSARY.md](../GLOSSARY.md), the docs and the changelog capitalise every glossary term. In `app_en.arb` only these terms keep their capitals in the middle of a sentence, because they name something particular to the app or to Paperless:

- Instance
- API Key, API Token
- Archive Chat, Document Chat
- Built-in Archive, Companion Mode
- Watched Folder
- Calendar, when it means the app's own Calendar (a calendar app on the device is a "calendar")

Every other term is an ordinary word and is written in lower case: document, library, account, source, reminder, share link, saved view, custom field, processing status, tag, correspondent, trash and so on. It gets a capital only at the start of a sentence or label ("Upload library", "Choose the library uploads go to").

When a string quotes a label from the app or the web interface, it keeps the spelling of that label ("under Settings, API keys").

The terminology table below lists terms, not their spelling within a sentence. The other languages follow their own spelling rules.

## Terminology table

Use these translations for the domain terms in [GLOSSARY.md](../GLOSSARY.md) and core navigation labels:

| English | German (`de`) | French (`fr`) | Spanish (`es`) | Italian (`it`) | Dutch (`nl`) | Polish (`pl`) | Portuguese (BR) (`pt_BR`) | Chinese (Simplified) (`zh_Hans`) | Japanese (`ja`) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Overview | Übersicht | Aperçu | Resumen | Panoramica | Overzicht | Przegląd | Visão geral | 概览 | 概要 |
| Instance | Instanz | Instance | Instancia | Istanza | Instantie | Instancja | Instância | 实例 | インスタンス |
| Instance Type | Instanztyp | Type d'instance | Tipo de instancia | Tipo di istanza | Instantietype | Typ instancji | Tipo de instância | 实例类型 | インスタンスの種類 |
| Built-in Archive | Integriertes Archiv | Archive intégrée | Archivo integrado | Archivio integrato | Ingebouwd archief | Wbudowane archiwum | Arquivo integrado | 内置归档 | 内蔵アーカイブ |
| Companion Mode | Companion-Modus | Mode compagnon | Modo complementario | Modalità companion | Companion-modus | Tryb towarzyszący | Modo complementar | 伴随模式 | コンパニオンモード |
| Document | Dokument | Document | Documento | Documento | Document | Dokument | Documento | 文档 | ドキュメント |
| Library | Bibliothek | Bibliothèque | Biblioteca | Libreria | Bibliotheek | Biblioteka | Biblioteca | 文库 | ライブラリ |
| Archive Chat | Archiv-Chat | Chat d'archive | Chat del archivo | Chat dell'archivio | Archief-chat | Czat archiwum | Chat do arquivo | 归档聊天 | アーカイブチャット |
| Document Chat | Dokument-Chat | Chat du document | Chat del documento | Chat del documento | Document-chat | Czat dokumentu | Chat do documento | 文档聊天 | ドキュメントチャット |
| Source / Sources | Quelle / Quellen | Source / Sources | Fuente / Fuentes | Fonte / Fonti | Bron / Bronnen | Źródło / Źródła | Fonte / Fontes | 来源 | ソース |
| Calendar | Kalender | Calendrier | Calendario | Calendario | Agenda | Kalendarz | Calendário | 日历 | カレンダー |
| Reminder | Erinnerung | Rappel | Recordatorio | Promemoria | Herinnering | Przypomnienie | Lembrete | 提醒 | リマインダー |
| Share Link | Freigabelink | Lien de partage | Enlace compartido | Link di condivisione | Deellink | Link udostępniania | Link de compartilhamento | 分享链接 | 共有リンク |
| Saved View | Gespeicherte Ansicht | Vue enregistrée | Vista guardada | Vista salvata | Opgeslagen weergave | Zapisany widok | Visualização salva | 已保存视图 | 保存済みビュー |
| Processing Status | Verarbeitungsstatus | État de traitement | Estado de procesamiento | Stato di elaborazione | Verwerkingsstatus | Status przetwarzania | Status de processamento | 处理状态 | 処理ステータス |
| Account | Konto | Compte | Cuenta | Account | Account | Konto | Conta | 账号 | アカウント |
| Watched Folder | Überwachter Ordner | Dossier surveillé | Carpeta supervisada | Cartella monitorata | Gevolgde map | Monitorowany folder | Pasta monitorada | 监控文件夹 | 監視フォルダー |
| Widget | Widget | widget | widget | widget | widget | widżet | widget | 小组件 | ウィジェット |
| Recent Search | Letzte Suche | Recherche récente | Búsqueda reciente | Ricerca recente | Recente zoekopdracht | Ostatnie wyszukiwanie | Pesquisa recente | 最近搜索 | 最近の検索 |
| Custom Field | Benutzerdefiniertes Feld | Champ personnalisé | Campo personalizado | Campo personalizzato | Aangepast veld | Pole niestandardowe | Campo personalizado | 自定义字段 | カスタムフィールド |
| Proxy Header | Proxy-Header | En-tête de proxy | Encabezado de proxy | Intestazione proxy | Proxy-header | Nagłówek proxy | Cabeçalho de proxy | 代理请求头 | プロキシヘッダー |
| Client Certificate | Client-Zertifikat | Certificat client | Certificado de cliente | Certificato client | Clientcertificaat | Certyfikat klienta | Certificado de cliente | 客户端证书 | クライアント証明書 |
| API Key | API-Schlüssel | Clé API | Clave de API | Chiave API | API-sleutel | Klucz API | Chave de API | API 密钥 | API キー |
| API Token | API-Token | Jeton API | Token de API | Token API | API-token | Token API | Token de API | API 令牌 | API トークン |
| Pinned Document | Angeheftetes Dokument | Document épinglé | Documento fijado | Documento fissato | Vastgezet document | Przypięty dokument | Documento fixado | 已固定文档 | ピン留めしたドキュメント |
| Correspondent | Korrespondent | Correspondant | Corresponsal | Corrispondente | Correspondent | Korespondent | Correspondente | 通信方 | 通信相手 |
| Document Type | Dokumenttyp | Type de document | Tipo de documento | Tipo di documento | Documenttype | Typ dokumentu | Tipo de documento | 文档类型 | ドキュメントタイプ |
| Storage Path | Speicherpfad | Chemin de stockage | Ruta de almacenamiento | Percorso di archiviazione | Opslagpad | Ścieżka przechowywania | Caminho de armazenamento | 存储路径 | 保存パス |
| Tag | Tag | Étiquette | Etiqueta | Tag | Tag | Tag | Etiqueta | 标签 | タグ |
| Trash | Papierkorb | Corbeille | Papelera | Cestino | Prullenbak | Kosz | Lixeira | 回收站 | ゴミ箱 |
