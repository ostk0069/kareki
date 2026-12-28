# kareki

[English](README.md) | **日本語**

<img width="1645" height="496" alt="header image" src="https://github.com/user-attachments/assets/dc3b1903-8ff1-4556-9d4e-ac847e3c8bd0" />

[![pub package](https://img.shields.io/pub/v/kareki.svg)](https://pub.dev/packages/kareki)
[![CI](https://github.com/ostk0069/kareki/actions/workflows/ci.yaml/badge.svg)](https://github.com/ostk0069/kareki/actions/workflows/ci.yaml)
[![License: MIT](https://img.shields.io/badge/license-MIT-purple.svg)](LICENSE)

> 枯木 (kareki): 剪定が必要な、生命を失った枝。

`kareki` は、**Dart / Flutter のワークスペース全体からデッドコードを見つけるツール**です。

`dart analyze` が検出する未使用宣言は、基本的に単一パッケージ内の private なものに限られます。`kareki` は Melos / pub workspace 内のパッケージを横断して参照関係を解析し、使われていない public API、どこからも import されていないファイル、`pubspec.yaml` に残ったままの不要な依存パッケージなどを検出します。

> **kareki をお使いの方へ：** 勤務先の OSS 開発支援制度への申請のため、利用実績を集めています。よろしければ、会社名やリポジトリ名を [Issue #55](https://github.com/ostk0069/kareki/issues/55) にコメントしていただけると助かります。非公開で共有したい場合は、Issue 内の連絡先から DM でもお知らせいただけます。

## Why kareki?

|  | 特徴 |
|---|---|
| 🌲 | **ワークスペースを横断して解析** — Melos / pub workspace 内のすべてのパッケージについて、相互の参照関係を解析 |
| 🔓 | **public API も検出** — `dart analyze` では見つからない、未使用の public なクラス、メソッド、フィールドも対象に |
| 🧬 | **コード生成ライブラリに対応** — freezed / json_serializable / riverpod / auto_route / go_router / drift / hive 向けのプリセットを用意 |
| 🧪 | **テストからしか使われていないコードを検出** — `lib/` 配下にあり、同じパッケージのテストからしか参照されていないコードを検出 |
| 📉 | **段階的に導入可能** — ベースラインを作成すれば、既存の検出結果を残したまま、新たに増えたデッドコードだけを CI で検出可能に |
| 🩺 | **不要になった設定を確認** — `kareki doctor` で、対象がなくなった `ignore` 設定や 抑制コメントを確認 |
| ⚙️ | **CI で使いやすい設計** — JSON 形式の出力、結果に応じた終了コード、環境に依存しないベースラインに対応 |

## What it finds

| ルール | 検出対象 |
|---|---|
| `unused_element` | ワークスペースの起点から到達できない public / private のクラス、関数、メソッド、getter、setter、フィールド、enum とその値、トップレベル変数、extension、extension type、typedef、名前付きコンストラクタ |
| `unused_file` | ほかのファイルから `import`、`part`、`export` されていない `.dart` ファイル |
| `unused_pub_dependency` | `pubspec.yaml` に記載されているものの、ソース、解析設定、ネイティブプラグイン、フォントアセットのいずれでも使用が確認できない依存パッケージ |
| `test_only_used` | `lib/` 配下にあり、テストコード（`*_test.dart`、`test/`、`integration_test/` 配下）からしか参照されていない public 宣言 |
| `unused_parameter` | 関数、メソッド、名前付きコンストラクタの本体や初期化処理で一度も参照されていない引数。Dart 標準の `unused_element_parameter` では検出できない必須引数や public API も対象です。 |
| `unused_parameter_optional` | ワークスペース内のどの呼び出し元からも値を渡されていない省略可能な引数（名前付き引数またはオプショナル位置引数）。単一ライブラリ内の private な省略可能引数だけを調べる Dart 標準の `unused_element_parameter` と異なり、public API やパッケージをまたぐ呼び出しも対象です。 |
| `unused_l10n` | Flutter gen-l10n のテンプレート ARB に定義され、生成出力以外から getter／method が参照されていない翻訳キー。 |
| `unused_asset` | Flutter の登録 asset／font family と FlutterGen の XML 色定義のうち、生成出力以外から参照されていないもの。 |

## Tool comparison

| 機能 | **kareki** | [ciach](https://github.com/leancodepl/ciach) | [Dart Code Linter](https://github.com/bancolombia/dart-code-linter) | [dependency_validator](https://github.com/Workiva/dependency_validator) | [Dart 標準解析](https://dart.dev/tools/diagnostics/unused_element) |
|---|:---:|:---:|:---:|:---:|:---:|
| [未使用の public 宣言・メンバーの検出](doc/comparison.ja.md#未使用の-public-宣言メンバー) | ✅ | ✅ | ✅ | — | — |
| [未使用の private 宣言・メンバーの検出](doc/comparison.ja.md#未使用の-private-宣言メンバー) | ✅ | ✅ | ✅ | — | ✅ |
| [public enum の未使用値の検出](doc/comparison.ja.md#public-enum-の未使用値) | ✅ | ✅ | ✅ | — | — |
| [起点から到達できない public 宣言の循環参照の検出](doc/comparison.ja.md#起点から到達できない-public-宣言の循環参照) | ✅ | ✅ | — | — | — |
| [未使用 Dart ファイルの検出](doc/comparison.ja.md#未使用-dart-ファイル) | ✅ | △ | ✅ | — | — |
| [未使用の pub 依存パッケージの検出](doc/comparison.ja.md#未使用の-pub-依存パッケージ) | ✅ | — | — | ✅ | — |
| [呼び出し元から渡されない public API の省略可能な引数の検出](doc/comparison.ja.md#呼び出し元から渡されない-public-api-の省略可能な引数) | ✅ | ✅ | — | — | — |
| [テストからしか使われない public 宣言の検出](doc/comparison.ja.md#テストからしか使われない-public-宣言) | ✅ | ✅ | — | — | — |
| [l10n 専用の未使用検査](doc/comparison.ja.md#未使用の翻訳キー) | ✅ | ✅ | ✅ | — | — |
| [ベースラインによる新規指摘だけの報告](doc/comparison.ja.md#ベースラインによる新規指摘だけの報告) | ✅ | — | — | — | — |
| [不要な除外設定・ベースライン項目の検査](doc/comparison.ja.md#不要な除外設定ベースライン項目の検査) | ✅ | — | — | — | — |
| 未使用 public 宣言の自動削除 | 対応予定なし | ✅ | — | — | — |

△ は部分対応です。

各ツールの設定条件・制限、比較した版は[詳しい説明](doc/comparison.ja.md)を参照してください。

## Install

```yaml
# pubspec.yaml
dev_dependencies:
  kareki: ^0.10.2
```

```sh
dart pub get
```

## Usage

プロジェクトの依存パッケージを取得し、コード生成を実行してから、
ワークスペースのルートで次のコマンドを実行します。

```sh
dart run kareki
```

事前準備、オプション、解析警告については、[CLI リファレンス](doc/cli.ja.md)を参照してください。

## Adopting on an existing codebase

最初からすべてのデッドコードを修正する必要はありません。現在の検出結果を確認してからベースラインとして保存しておけば、それ以降に増えたデッドコードだけを CI で検出できます。

```sh
dart run kareki --baseline .kareki-baseline.json --write-baseline
```

詳しくは、[ベースライン](doc/baseline.ja.md) を参照してください。

## Keeping the config honest

ファイルの移動や名前の変更、パッケージの削除を重ねると、除外設定や依存パッケージの許可リストに不要な項目が残ることがあります。`kareki doctor` を実行すると、現在のコードと一致しなくなった設定を確認できます。

```sh
dart run kareki doctor
```

詳しくは、[Doctor](doc/doctor.ja.md) を参照してください。

## Documentation

[ドキュメントサイト](https://ostk0069.github.io/kareki/ja/)から読むことも、Markdown の原文を直接読むこともできます。

- [CLI リファレンス](doc/cli.ja.md) — コマンドの使い方、オプション、終了コード
- [設定](doc/configuration.ja.md) — `kareki-config.yaml` の書き方、プリセットや除外・抑制の設定方法
- [ベースライン](doc/baseline.ja.md) — 現在の検出結果を保存し、新しく増えたデッドコードだけを検出する方法
- [Doctor](doc/doctor.ja.md) — 不要になった除外設定や抑制コメントを見つける方法
- [解析の仕組み](doc/how-it-works.ja.md) — デッドコードを検出する仕組み、解析の起点、保証できないこと、対応バージョン
- [類似ツールとの比較](doc/comparison.ja.md) — ciach、Dart Code Linter などの Dart 向けツールとの違い
- [運用のベストプラクティス](doc/operations.ja.md) — cron と AI エージェントで定期的にクリーンアップ PR を作る方法

## License

MIT License です。詳しくは [LICENSE](LICENSE) を参照してください。
