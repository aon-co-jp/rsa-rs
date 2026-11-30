# PORTING.md — 依存元への導入 / Adopting rsa-rs in a repository

約束事(保証しないこと・変更ルール・報告先)は [POLICY.md](POLICY.md)。 / Rules and promises: see [POLICY.md](POLICY.md).

## 日本語

### 1. 何が `rsa` を引いているか確認
```bash
cargo tree -i rsa            # 通常ビルド。空なら Cargo.lock にだけ載っている (ビルドされない)
cargo tree -i rsa -e all --target all
```
* `sqlx-mysql 0.8.x` → `rsa 0.9.x` (OAEP 暗号化のみ) → **`compat-0.9`**
* `russh 0.62/0.63`, `ssh-key 0.7.0-rc.x` → `rsa 0.10.0-rc.x` (署名/検証) → **`compat-0.10`**

### 2. `Cargo.toml` に追加 (小さな別コミットで)
```toml
[patch.crates-io]
rsa = { git = "https://github.com/aon-co-jp/rsa-rs", tag = "v0.1.0", version = "=<ロックのrsa版>" }   # path = "../rsa-rs/compat-0.10" でも可
rsa-090 = { package = "rsa", git = "https://github.com/aon-co-jp/rsa-rs", tag = "v0.1.0", version = "=0.9.10" }   # 0.9.x を引く場合のみ
```
CI では `rsa-rs` を兄弟ディレクトリに checkout する (open-web-server の `open-cpu` と同じ方式)。
`git = ` 指定は公開リポジトリなので認証は不要(path 指定でも可)。同じ repo に `rsa` が 2 つあるため `version = "=…"` が必須。

### 3. ロックの更新
```bash
cargo update -p crypto-bigint --precise 0.7.10   # 互換層の要求。ctutils も追従して上がる
cargo build && cargo test
```
`failed to select a version for crypto-bigint` が出たら、上の update を先に行う。

### 4. 受け入れ確認
* 通常ビルドに `rsa` が出る場合: `cargo tree -i rsa` が `(…/rsa-rs/compat-…)` を指すこと。
* 署名を使う場合: `ssh-keygen -Y verify` で相互運用を確認 (`scripts/interop.sh` 参照)。
* `cargo audit` で RUSTSEC-2023-0071 が消えること (patch 後は `rsa` が registry 由来ではなくなる)。
  ※ audit が path 依存を無視するだけで、安全性を意味しない。README の限界を理解した上で運用する。

### 5. 互換の差 (上流との違い)
* PSS、PKCS#1 v1.5 暗号化、multi-prime、serde、`hazmat` は無い。呼ぶとコンパイルエラー。
* 署名/復号は常にブラインディングする (rng を渡さない API でも OS 乱数を使う)。
* 3 素数以上の秘密鍵は `from_components` が `Error::InvalidPrime` を返す。
* `RsaPrivateKey::validate()` は構築時に検査済みのため常に `Ok`。
* `compat-0.9` は公開鍵と OAEP 暗号化のみ。

### 6. 新しい API が必要になったら
依存元のソースで実際の呼び出しを確認 → RFC 8017 の該当節を根拠に `core/` へ → 既知回答テスト → 互換層の薄いラッパ。

## English

How to use `rsa-rs` in another Rust project. Take it one step at a time.

### 1. Find out who uses `rsa`

```bash
cargo tree -i rsa
```

* If the answer is empty, `rsa` is only written in `Cargo.lock` and is never built. You may still want to patch it, so scanners stop complaining.
* `sqlx-mysql` uses `rsa` 0.9 → use `compat-0.9`.
* `russh` and `ssh-key` use `rsa` 0.10 → use `compat-0.10`.

### 2. Add a patch (in its own small commit)

Add this to the project's `Cargo.toml`. Keep this change in a separate, small commit, so it is easy to undo.

```toml
[patch.crates-io]
rsa = { git = "https://github.com/aon-co-jp/rsa-rs", tag = "v0.1.0", version = "=<the rsa version in your Cargo.lock>" }
```

Two things to know:

* There are two crates called `rsa` inside this one repository. That is why the `version = "=…"` line is needed: it tells Cargo which one you mean. For `rsa` 0.9 you must also rename it, like `rsa-090 = { package = "rsa", git = …, version = "=0.9.10" }`.
* You can also use a path to a local copy (`path = "../rsa-rs/compat-0.10"`). In CI, check `rsa-rs` out next to your project.

### 3. Update the lock file

```bash
cargo update -p crypto-bigint --precise 0.7.10
cargo build && cargo test
```

If Cargo says `failed to select a version for crypto-bigint`, run the first command and try again. `rsa-rs` needs `crypto-bigint` 0.7.10 or newer.

### 4. Check that it worked

* `cargo tree -i rsa` should now point to `rsa-rs`, not to crates.io.
* If you sign things, check the result with `ssh-keygen -Y verify` (see `scripts/interop.sh`).
* `cargo audit` should no longer show RUSTSEC-2023-0071. **Be careful:** the audit tool only ignores the replacement, because it is not from crates.io. That does not prove our code is safe. Read the limits in the README.
* Compare test results before and after the patch. They should be the same.

### 5. What is different from the real `rsa`?

* No PSS, no PKCS#1 v1.5 encryption, no multi-prime keys, no serde, no `hazmat`. If you call them, it will not compile.
* Blinding is always on, even if you give no random source.
* Private keys with three or more primes are refused (`Error::InvalidPrime`).
* `RsaPrivateKey::validate()` always says `Ok`, because the key is already checked when it is built.
* `compat-0.9` has only public keys and OAEP encryption.

### 6. What if I need a new function?

1. Look at the real code of the project that calls it. Make sure it really needs the function.
2. Write it in `core/`, following the right part of RFC 8017.
3. Add a known-answer test (made with OpenSSL) or an interop test.
4. Add a thin wrapper in the compat folder.

Never guess. If you are not sure how something should behave, check the upstream docs, tests and source.

## API 方針: REST 全廃・gRPC / Connect へ (2026-11-04)

### 日本語
- **REST は全廃する。新しい API は REST で作らない。** ブラウザや `curl` から呼ぶ API は **Connect の単純呼び出し**(`POST /<パッケージ>.<Service>/<Method>`、`content-type: application/json`、本文は JSON)、サービス間は **gRPC / gRPC-web**(RPoem の管理API `open_runo.admin.v1.Admin` と同じ流儀)。ストリーミングは、必要になってから。
- **既存の REST は、触るときに順に移す。** 移したら旧 REST の経路は消す。移行が終わるまで残るが、**新規には追加しない**。
- **JSON は RS-JSON に統一**する(読み込みは `from_str_secure` / `parse_secure` でサイズ・深さ・重複キーの上限つき、書き出しは `rust_json::fast`)。ブラウザの WASM に `prost` は入れない(サイズが増えるため)。
- **例外(自分たちの API ではなく、相手の規格が決めているもの)**: ACME、OAuth/OIDC のコールバック、第三者(GitHub など)からの Webhook、ヘルスチェック、静的ファイル配信、OTLP など。これらは規格どおりの HTTP を受ける。
- 参考実装: `RPoem`(`open_runo.admin.v1.Admin`)、`open-easy-web`(`server/src/connect.rs`、`proto/open_easy_web/admin/v1/admin.proto`)。
- ※ このリポジトリのコードが既に方針どおりかどうかは、各リポジトリの現状による。この節は方針の記録であり、コードの変更を意味しない。

### English
- **REST is being abolished. New APIs are not built as REST.** APIs called from browsers or `curl` use **Connect unary calls** (`POST /<package>.<Service>/<Method>`, `content-type: application/json`, JSON body); service-to-service calls use **gRPC / gRPC-web** (the same style as RPoem's admin API `open_runo.admin.v1.Admin`). Streaming only when it is actually needed.
- **Existing REST endpoints are migrated one by one, when they are touched.** The old REST route is removed once migrated. Until migration is finished they remain, but **no new ones are added**.
- **JSON is unified on RS-JSON**: reading with `from_str_secure` / `parse_secure` (size, depth and duplicate-key limits), writing with `rust_json::fast`. `prost` is not put into browser WASM (it would grow the binary).
- **Exceptions (shapes dictated by someone else's standard, not our own API)**: ACME, OAuth/OIDC callbacks, webhooks from third parties (e.g. GitHub), health checks, static file serving, OTLP, and so on. These accept plain HTTP as the standard requires.
- Reference implementations: `RPoem` (`open_runo.admin.v1.Admin`) and `open-easy-web` (`server/src/connect.rs`, `proto/open_easy_web/admin/v1/admin.proto`).
- Note: whether the code in a given repository already follows this policy depends on that repository. This section records the policy; it does not mean the code has been changed.

### Deutsch (KI-Übersetzung, redaktionell überarbeitet; noch nicht von Muttersprachlern geprüft)
- **REST wird vollständig abgeschafft; neue APIs entstehen nicht mehr als REST.** APIs, die aus dem Browser oder per `curl` aufgerufen werden, verwenden **unäre Connect-Aufrufe** (`POST /<Paket>.<Service>/<Methode>`, `content-type: application/json`, JSON-Body). Zwischen Diensten kommen **gRPC bzw. gRPC-web** zum Einsatz, im selben Stil wie die Admin-API von RPoem (`open_runo.admin.v1.Admin`). Streaming wird erst ergänzt, wenn es tatsächlich gebraucht wird.
- **Bestehende REST-Endpunkte werden schrittweise umgestellt, und zwar immer dann, wenn man ohnehin an ihnen arbeitet.** Sobald ein Endpunkt umgestellt ist, wird die alte REST-Route entfernt. Bis zum Abschluss der Migration bleiben die übrigen bestehen, es werden aber **keine neuen mehr hinzugefügt**.
- **JSON wird einheitlich über RS-JSON verarbeitet**: Gelesen wird mit `from_str_secure` bzw. `parse_secure` (mit Obergrenzen für Größe, Verschachtelungstiefe und doppelte Schlüssel), geschrieben mit `rust_json::fast`. `prost` wird nicht in das Browser-WASM aufgenommen, da es die Datei vergrößern würde.
- **Ausnahmen (Schnittstellen, deren Form ein fremder Standard vorgibt und die nicht zu unserer eigenen API gehören)**: ACME, OAuth/OIDC-Callbacks, Webhooks von Drittanbietern (z. B. GitHub), Health-Checks, die Auslieferung statischer Dateien, OTLP und Ähnliches. Diese nehmen, wie vom jeweiligen Standard verlangt, gewöhnliches HTTP entgegen.
- Referenzimplementierungen: `RPoem` (`open_runo.admin.v1.Admin`) und `open-easy-web` (`server/src/connect.rs`, `proto/open_easy_web/admin/v1/admin.proto`).
- Hinweis: Ob der Code eines einzelnen Repositorys diese Richtlinie bereits erfüllt, hängt vom jeweiligen Repository ab. Dieser Abschnitt dokumentiert lediglich die Richtlinie; er besagt nicht, dass der Code schon angepasst wurde.

### Русский (перевод выполнен с помощью ИИ и отредактирован; носителями языка пока не проверен)
- **От REST мы полностью отказываемся; новые API больше не создаются в стиле REST.** API, к которым обращаются из браузера или через `curl`, используют **унарные вызовы Connect** (`POST /<пакет>.<Service>/<Method>`, `content-type: application/json`, тело запроса — JSON). Для взаимодействия между сервисами применяются **gRPC и gRPC-web** — в том же стиле, что и административный API RPoem (`open_runo.admin.v1.Admin`). Потоковая передача данных добавляется лишь тогда, когда в ней действительно возникает необходимость.
- **Существующие REST-эндпоинты переводятся поэтапно — по мере того, как с ними приходится работать.** После перевода старый REST-маршрут удаляется. Пока миграция не завершена, оставшиеся эндпоинты сохраняются, но **новые не добавляются**.
- **Работа с JSON унифицирована на основе RS-JSON**: чтение — через `from_str_secure` или `parse_secure` (с ограничениями на размер, глубину вложенности и повторяющиеся ключи), запись — через `rust_json::fast`. `prost` в браузерный WASM не включается, поскольку это увеличило бы размер файла.
- **Исключения (интерфейсы, форму которых определяет чужой стандарт, а не наш собственный API)**: ACME, обратные вызовы OAuth/OIDC, вебхуки сторонних сервисов (например, GitHub), проверки работоспособности, раздача статических файлов, OTLP и тому подобное. Такие интерфейсы принимают обычный HTTP, как того требует соответствующий стандарт.
- Эталонные реализации: `RPoem` (`open_runo.admin.v1.Admin`) и `open-easy-web` (`server/src/connect.rs`, `proto/open_easy_web/admin/v1/admin.proto`).
- Примечание: соответствует ли код конкретного репозитория этой политике, зависит от самого репозитория. Данный раздел лишь фиксирует политику и не означает, что код уже изменён.

## API 方針の補足: 用語の整理と使い分け (2026-11-04)

### 日本語
**1つに統一するものではなく、別の層の話です。** 「REST の代わり」になるのは Connect・gRPC・GraphQL だけで、WASM は画面を作る技術です。

| 用語 | 何か | REST の代わりか |
|---|---|---|
| REST | URL と HTTP メソッドで操作を表す API の作り方 | 全廃する側 |
| **Connect** | `POST /サービス名/メソッド名` に JSON を送る形式。`curl` でもブラウザの `fetch` でも呼べる | はい(**採用**) |
| **gRPC** | 同じ「サービス/メソッド」の考え方を、バイナリ(protobuf)と HTTP/2 で行う形式。速く、ストリーミングも得意 | はい(**サービス同士に採用**) |
| gRPC-web | gRPC のブラウザ向けの変形版 | はい(必要なら) |
| GraphQL | 欲しい項目を問い合わせる形式 | 一部だけ(**問い合わせ(読み取り)専用**) |
| WASM | Rust をブラウザの中で動かす仕組み | いいえ(画面を作る技術) |

- **ブラウザの画面や `curl` から呼ぶ API は Connect**(POST、JSON を RS-JSON で読み書き)。ブラウザの WASM は素の gRPC を話せず、Connect なら `fetch` のままで、`prost` を足さずに済む(画面のサイズも増えない)。
- **サービス同士の通信(サーバー間、重い処理、ストリーミング)は gRPC。** 多くは Connect で足りるので、ストリーミングが必要になった所だけ gRPC に上げる。
- **GraphQL は、まとめて問い合わせたいときの読み取り専用。** 書き込み(操作)には使わない。
- **WASM は画面を作る技術として、そのまま使う。** 画面から呼ぶ API が Connect になっただけ。
- 外部の規格が形を決めるもの(ACME、OAuth のコールバック、第三者の Webhook、ヘルスチェック、静的ファイル、OTLP)は、規格どおりの HTTP のまま。
- **迷ったら Connect。**

### English
**These are not alternatives to unify; they sit at different layers.** Only Connect, gRPC and GraphQL can replace REST; WASM is a way to build the UI.

| Term | What it is | Replaces REST? |
|---|---|---|
| REST | API style that expresses operations through URLs and HTTP methods | The thing being abolished |
| **Connect** | `POST /Service/Method` with a JSON body; callable from `curl` and from a browser `fetch` | Yes (**adopted**) |
| **gRPC** | The same service/method idea over binary (protobuf) and HTTP/2; fast, good at streaming | Yes (**for service-to-service**) |
| gRPC-web | A browser-friendly variant of gRPC | Yes (if needed) |
| GraphQL | A query language: ask for exactly the fields you want | Partly (**read-only queries**) |
| WASM | Runs Rust inside the browser | No (a UI technology) |

- **APIs called from browser screens or `curl` use Connect** (POST, JSON read and written with RS-JSON). Browser WASM cannot speak plain gRPC; with Connect it stays a `fetch`, and `prost` is not needed (the binary does not grow).
- **Service-to-service calls (server to server, heavy work, streaming) use gRPC.** Connect is enough in most places; move a call to gRPC only where streaming is actually needed.
- **GraphQL is read-only**, for queries that gather several pieces of data. It is not used for writes (operations).
- **WASM stays as the way to build the UI.** The API it calls simply became Connect.
- Interfaces whose shape an outside standard dictates (ACME, OAuth callbacks, third-party webhooks, health checks, static files, OTLP) stay plain HTTP.
- **When in doubt, use Connect.**

### Deutsch (KI-Übersetzung, sprachlich überarbeitet; noch nicht von Muttersprachlern geprüft)
**Es geht nicht darum, eine einzige Technik auszuwählen – die Begriffe liegen auf unterschiedlichen Ebenen.** Als Ersatz für REST kommen nur Connect, gRPC und GraphQL in Frage; WASM dagegen ist eine Technik, mit der die Benutzeroberfläche gebaut wird.

| Begriff | Was ist das? | Ersatz für REST? |
|---|---|---|
| REST | Ein API-Stil, bei dem Operationen über URLs und HTTP-Methoden ausgedrückt werden | wird abgeschafft |
| **Connect** | `POST /Dienst/Methode` mit JSON im Body; aufrufbar mit `curl` ebenso wie mit `fetch` im Browser | ja (**gewählt**) |
| **gRPC** | Dasselbe Prinzip aus Dienst und Methode, aber über binäres protobuf und HTTP/2; schnell und gut für Streaming geeignet | ja (**zwischen Diensten**) |
| gRPC-web | Eine für den Browser angepasste Variante von gRPC | ja (bei Bedarf) |
| GraphQL | Abfragesprache, mit der man genau die benötigten Felder anfordert | teilweise (**nur für lesende Abfragen**) |
| WASM | Führt Rust-Code direkt im Browser aus | nein (Technik für die Oberfläche) |

- **APIs, die von Browseroberflächen oder per `curl` aufgerufen werden, verwenden Connect** (POST; JSON wird mit RS-JSON gelesen und geschrieben). WASM im Browser kann kein reines gRPC sprechen. Mit Connect bleibt es bei einem gewöhnlichen `fetch`, und `prost` ist nicht nötig – die WASM-Datei wird dadurch nicht größer.
- **Für die Kommunikation zwischen Diensten (Server zu Server, rechenintensive Aufgaben, Streaming) wird gRPC eingesetzt.** In den meisten Fällen reicht Connect aus; auf gRPC wird nur dort umgestellt, wo Streaming tatsächlich gebraucht wird.
- **GraphQL dient ausschließlich lesenden Abfragen**, wenn mehrere Informationen gebündelt abgefragt werden sollen. Für Schreibzugriffe (Operationen) wird es nicht verwendet.
- **WASM bleibt die Technik für die Oberfläche.** Geändert hat sich lediglich, dass die aufgerufene API nun auf Connect beruht.
- Schnittstellen, deren Form durch einen externen Standard festgelegt ist (ACME, OAuth-Callbacks, Webhooks von Drittanbietern, Health-Checks, statische Dateien, OTLP), bleiben gewöhnliches HTTP.
- **Im Zweifel: Connect.**

### Русский (перевод выполнен с помощью ИИ и литературно отредактирован; носителями языка пока не проверен)
**Это не варианты, из которых нужно выбрать один, а технологии разных уровней.** Заменить REST могут только Connect, gRPC и GraphQL; WASM же — это способ создания пользовательского интерфейса.

| Термин | Что это | Заменяет REST? |
|---|---|---|
| REST | Стиль построения API, при котором операции выражаются через URL и HTTP-методы | отменяется |
| **Connect** | `POST /Сервис/Метод` с телом в формате JSON; вызывается как из `curl`, так и из браузерного `fetch` | да (**выбран**) |
| **gRPC** | Тот же принцип «сервис — метод», но поверх двоичного формата protobuf и HTTP/2; работает быстро и хорошо подходит для потоковой передачи | да (**для связи между сервисами**) |
| gRPC-web | Адаптированный для браузера вариант gRPC | да (при необходимости) |
| GraphQL | Язык запросов: клиент запрашивает ровно те поля, которые ему нужны | частично (**только запросы на чтение**) |
| WASM | Позволяет выполнять код на Rust прямо в браузере | нет (технология для интерфейса) |

- **API, которые вызываются из браузерных интерфейсов или через `curl`, строятся на Connect** (POST; JSON читается и записывается через RS-JSON). Браузерный WASM не умеет работать с «чистым» gRPC. С Connect достаточно обычного `fetch`, а `prost` не требуется — размер WASM-файла не увеличивается.
- **Для обмена между сервисами (сервер — сервер, ресурсоёмкие задачи, потоковая передача) применяется gRPC.** В большинстве случаев достаточно Connect; на gRPC переходят только там, где потоковая передача действительно необходима.
- **GraphQL используется только для чтения**, когда нужно получить сразу несколько связанных данных. Для записи (операций) он не применяется.
- **WASM по-прежнему остаётся технологией для интерфейса.** Изменилось лишь то, что вызываемый им API теперь построен на Connect.
- Интерфейсы, форма которых задана внешним стандартом (ACME, обратные вызовы OAuth, вебхуки сторонних сервисов, проверки работоспособности, статические файлы, OTLP), остаются обычным HTTP.
- **Если есть сомнения — выбирайте Connect.**

## 状況 / Status (2026-11-24)

**日本語.**
* v0.1.0 タグ + GitHub Release 済み。依存元 9 リポジトリが `[patch]` で採用(README の採用表)。VPS の `version-control` 巡回では RUSTSEC-2023-0071 は「対策済み(差し替え)」として別枠に出る。
* **REST は持たない**: これはライブラリで HTTP サーバー/クライアントのコードは無い。API 方針(Connect / gRPC)は他リポジトリ向けの記録。
* 未了(正直に): 第三者監査なし / 命令列レベルの定数時間確認なし / MySQL 実サーバー試験なし / 上流 `rsa` 0.10.0 正式版との互換は未検証 / LINE 通知トークンは持ち主の設定待ち(version-control 側)。

**English.**
* Tagged v0.1.0 with a GitHub Release. Nine dependent repositories use it through `[patch]` (see the adoption table in the README). In the VPS `version-control` patrol, RUSTSEC-2023-0071 now shows as "mitigated (replaced)" in its own list.
* **No REST here**: this is a library with no HTTP server or client code. The Connect / gRPC policy is a record for other repositories.
* Not done (honestly): no third-party audit; no instruction-level constant-time review; no live MySQL server test; compatibility with upstream `rsa` 0.10.0 final is unverified; the LINE token is waiting for the owner (in `version-control`).


## Versionless API の方針 / Versionless API policy (2026-11-25)
**日本語**: このリポジトリのAPIは **Versionless**(URL・パッケージ名に `v1` 等を付けず、互換性を壊さず足すだけで進化させる)。欄は足すだけ・足す欄は省略可能・知らない欄は無視・名前変更は新名を足して旧を非推奨に(期限は既定で6か月以上、使用0を確認してから削除)・enumは未知の値を許容・安全上の緊急修正は例外。既存の `.v1` は呼び出し側を壊さないよう当面残し、版なしの別名を追加して段階的に畳む。詳細・出典は [`runo/API-POLICY.md`](https://github.com/aon-co-jp/runo/blob/main/API-POLICY.md) 末尾。適用はこれから順に行う。
**English**: This repository's APIs are **Versionless**: no `v1` in URLs or package names; evolve by adding only, without breaking compatibility. Only add fields, new fields are optional, ignore unknown fields, rename by adding the new name and deprecating the old (default deadline 6 months or more, remove only after confirming zero use), tolerate unknown enum values, emergency security fixes are the exception. Existing `.v1` names stay for now so callers do not break; a versionless alias is added and `.v1` is retired in stages. Details and sources: the end of [`runo/API-POLICY.md`](https://github.com/aon-co-jp/runo/blob/main/API-POLICY.md). Rollout is step by step.

## 完成まで作り切る方針 / Finish everything policy (2026-11-27)
**日本語**: 全リポジトリで、**未確認は自動で確認し、未実施は実施し、未了は完成させる**(確認を求めず進める)。使用頻度が低いと判断される機能や、**1から作り直す大規模開発になる内容でも、やめずに最後まで開発・TEST・DEBUGする**(別の方式で済ませない、後回しにしない)。進め方: 調査(英語・日本語の検索とGitHub) → 設計 → 実装 → 実機/実データで確認 → 失敗は原因を直して再試験 → README・CLAUDE・PORTING・POLICY を日英で更新 → push。「できた」と書くのは実測した範囲だけ、確認できなかった所は「未確認」と正直に書く。例外(確認を取る): 元に戻せない削除、秘密の公開、所有者の認証・決済・実機操作が要るもの、利用者のシステム設定の変更。
**English**: In every repository, **verify what is unverified, do what is not yet done, and finish what is unfinished** automatically, without asking. Even features that look rarely used, or work that means **a large rewrite from scratch, are developed, tested and debugged to the end** (no substituting another approach, no postponing). Method: research (English and Japanese search plus GitHub) -> design -> implement -> verify on real devices or data -> fix causes and retest on failure -> update README, CLAUDE, PORTING and POLICY in Japanese and English -> push. Write "done" only for what was measured, and say "unverified" honestly for the rest. Exceptions that still need confirmation: irreversible deletions, publishing secrets, anything needing the owner's authentication, payment or real-device actions, and changes to the user's system settings.
## なぜ作ったか / Why this exists (2026-11-28)

**日本語.**
- Rust の `rsa` クレートには、処理時間のわずかな差を測ると秘密鍵が漏れうる弱点 **RUSTSEC-2023-0071(Marvin Attack)** があり、上流に**修正版がない**。版を上げても直らない。
- aon-co-jp の多くのリポジトリは `rsa` を直接ではなく、依存の中で使っていた: `sqlx-mysql`(MySQL パスワードの OAEP 暗号化)と `ssh-key` / `russh`(SSH の RSA 署名・検証)。
- そこで、それらが**実際に呼ぶ部分だけ**を RFC 8017 に沿って自前で実装し、`[patch.crates-io]` で本物と差し替えた(`compat-0.9` / `compat-0.10`)。弱点の入口になる PKCS#1 v1.5 の暗号化・復号はわざと作らない。秘密鍵の計算は毎回ブラインディングし、結果も検算する。
- 正しさは OpenSSL の既知回答、`ssh-keygen` との相互運用、Wycheproof で確認した。
- 結果: 依存元 9 リポジトリが採用し、`version-control` の巡回では「対策済み(差し替え)」と表示される。
- **位置づけ: つなぎではなく、上流 `rsa` より攻撃面を小さく設計した恒久的な実装。** 上流との違い(確認済みの事実): ① PKCS#1 v1.5 の復号を持たないので Bleichenbacher/Marvin 型の復号オラクルが構造上ない ② 乱数を渡さない API でも必ずブラインディング(上流は無効のまま) ③ CRT の結果を m^e で検算し、不一致なら値を返さない(フォールト攻撃対策) ④ OAEP の検査は分岐なしのマスク演算で、失敗は 1 種類のエラー ⑤ 署名検証は再構成して比較(解析しない)。ただし第三者監査と命令列レベルの定数時間確認は未実施で、「定数時間」「監査済み」とは書かない。上流に修正版が出ても戻さず、こちらを保守する。

**English.**
- The Rust `rsa` crate has a weakness, **RUSTSEC-2023-0071 (the Marvin Attack)**: by measuring tiny timing differences, an attacker may learn a secret key. **There is no fixed version upstream**, so updating does not help.
- Many aon-co-jp projects did not use `rsa` directly. It came in through other libraries: `sqlx-mysql` (OAEP encryption of the MySQL password) and `ssh-key` / `russh` (RSA signing and checking for SSH).
- So we wrote **only the parts those libraries really call**, following RFC 8017, and swapped them in with `[patch.crates-io]` (`compat-0.9` / `compat-0.10`). We left out PKCS#1 v1.5 encryption and decryption on purpose, because that is the door the attack uses. Every private-key calculation is blinded with a fresh random number, and the result is double-checked.
- We checked it with OpenSSL known answers, `ssh-keygen` interop and Wycheproof test vectors.
- Result: nine dependent projects use it, and the `version-control` patrol shows the issue as "mitigated (replaced)".
- **Role: not a stopgap. It is a lasting implementation designed with a smaller attack surface than upstream `rsa`.** Checked differences: (1) no PKCS#1 v1.5 decryption, so there is no Bleichenbacher/Marvin-style decryption oracle at all; (2) blinding is always on, even when the caller gives no random source (upstream leaves it off); (3) the CRT result is double-checked with m^e, and nothing is returned on a mismatch (stops fault attacks); (4) OAEP checks use branch-free masks and one single error kind; (5) signatures are checked by rebuilding and comparing, never by parsing. Still, no third-party audit and no machine-code constant-time review have been done, so we do not call it "constant-time" or "audited". We will keep maintaining this code even if upstream ships a fix.


## 高速化と保守性 / Speed and low maintenance (2026-11-30)

**日本語.**
- **計測(WSL2・RSA-2048・release、`scripts/speed.sh`)**: 署名 2.91 ms → **2.18〜2.27 ms**(343 → 約 450 回/秒)、検証 114 µs → **55〜58 µs**(約 2 倍)。同じ機械の OpenSSL 3 は署名 0.99 ms・検証 28 µs で、まだ約 2 倍遅い。
- **何を変えたか**:
  1. 公開指数 e(65537)のべき乗を、窓表方式から素直な二乗乗算(二乗 16 回 + 乗算 1 回)に変更。指数は公開値なので、時間が e に依存しても秘密は漏れない。検証・結果検算・ブラインドに効く。
  2. ブラインドの組 (rᵉ, r⁻¹) を OpenSSL の BN_BLINDING と同じ方式で使い回す(使うたびに両方を二乗、32 回で作り直し)。重い逆元計算(約 0.5 ms)が 32 回に 1 回になる。取り出し中は空になるので、並行する呼び出しが同じ値を使うことはない。`std` 機能(既定で有効、`compat-0.10` でも有効)が必要で、無効なら従来どおり毎回作る。
- **残りの遅さの理由**: 時間の 9 割以上は CRT の 1024 ビットべき乗 2 回(各約 1 ms)で、これは `crypto-bigint` の定数時間べき乗の速さ。固定長 `Uint` に替えても速くならないことを実測した。自前の多倍長演算に替えれば速くなりうるが、定数時間性を自分で保証することになり、安全性の根拠が弱くなるので行わない。
- **確認**: 既知回答(OpenSSL とバイト一致)、使い回しの作り直しをまたいで 100 回署名しても毎回一致、4 スレッド同時署名でも一致、Wycheproof、`ssh-keygen`・`openssl` 相互運用、`ssh-key` 自身のテスト、すべて pass。
- **時間計測の修正**: 使い回しを入れると、交互に測る従来の試験で A/A(同じ種類の入力同士)でも |t| が 3〜5 になった。入力ではなく測り方(順番と使い回し周期の噛み合い)が原因だったので、先攻を毎回ランダムに決める方式に直した。直した後は有効・無効とも |t| はおおむね 2 以下。これは差が見えなかったという意味で、定数時間の証明ではない(命令列の確認は未実施のまま)。
- **保守を少なくする設計**: 依存は `crypto-bigint`・`crypto-primes`・`rand_core`・`zeroize`・`getrandom` だけ。互換層が上流の版の違いを吸収するので、コアは依存元の版上げで変わりにくい。実装範囲を「実際に呼ばれる API」に絞っているので、追従すべき API も少ない。
- **未了**: 依存元はタグ `v0.1.0` を参照しているため、この高速化はタグを切るまで届かない(タグ・リリースは持ち主の判断)。

**English.**
- **Measured (WSL2, RSA-2048, release, `scripts/speed.sh`)**: signing went from 2.91 ms to **2.18–2.27 ms** (343 → about 450 per second), and verifying went from 114 µs to **55–58 µs** (about twice as fast). OpenSSL 3 on the same machine signs in 0.99 ms and verifies in 28 µs, so we are still about 2× slower.
- **What changed**:
  1. Raising to the public exponent e (65537) now uses plain square-and-multiply (16 squarings and 1 multiply) instead of a window table. The exponent is public, so timing that depends on e leaks no secret. This speeds up verifying, the double-check and blinding.
  2. The blinding pair (rᵉ, r⁻¹) is reused the same way OpenSSL's BN_BLINDING does it: both are squared after each use, and the pair is rebuilt every 32 uses. So the slow inverse (about 0.5 ms) runs once per 32 calls. While a pair is in use the slot is empty, so two calls running at the same time never share a value. This needs the `std` feature (on by default, and on in `compat-0.10`). Without it, a new pair is made every time, as before.
- **Why the rest is still slow**: over 90% of the time is the two 1024-bit powers in CRT (about 1 ms each). That is the speed of `crypto-bigint`'s constant-time power. We measured that switching to fixed-size `Uint` does not make it faster. Our own big-number code could be faster, but then we would have to prove constant time ourselves, which would weaken the safety story, so we do not do it.
- **Checked**: known answers (byte-identical with OpenSSL), 100 signatures in a row across several pair rebuilds all identical, 4 threads signing at once all identical, Wycheproof, `ssh-keygen` and `openssl` interop, and `ssh-key`'s own tests. All pass.
- **Timing test fix**: with reuse on, the old alternating test showed |t| of 3–5 even in an A/A run (the same kind of input on both sides). The cause was the measuring order lining up with the reuse cycle, not the input. The test now picks which side goes first at random each round. After the fix, |t| is about 2 or less with reuse on or off. That only means no difference was seen; it is not a proof of constant time (machine-code review is still not done).
- **Built for low maintenance**: the only dependencies are `crypto-bigint`, `crypto-primes`, `rand_core`, `zeroize` and `getrandom`. The compat layers absorb upstream version changes, so the core rarely needs to change when dependents update. Because we only build the APIs that are really called, there is little to keep up with.
- **Not done yet**: dependents point at tag `v0.1.0`, so they will not get this speed-up until a new tag is made (tags and releases are the owner's decision).
