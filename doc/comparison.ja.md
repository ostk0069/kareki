---
title: 類似ツールとの比較
weight: 8
---

kareki は、ワークスペース全体の未使用コード検出と、CI での継続的な整理に重点を置いています。

## 機能比較

解析上の制限や必要なオプションは、以下の各機能の説明を参照してください。

| 機能 | **kareki** | [ciach][ciach-repo] | [Dart Code Linter][dcl-repo] | [dependency_validator][dependency-repo] | [Dart 標準解析][dart-unused] |
|---|:---:|:---:|:---:|:---:|:---:|
| [未使用の public 宣言・メンバーの検出](#未使用の-public-宣言メンバー) | ✅ | ✅ | ✅ | — | — |
| [未使用の private 宣言・メンバーの検出](#未使用の-private-宣言メンバー) | ✅ | ✅ | ✅ | — | ✅ |
| [public enum の未使用値の検出](#public-enum-の未使用値) | ✅ | ✅ | ✅ | — | — |
| [起点から到達できない public 宣言の循環参照の検出](#起点から到達できない-public-宣言の循環参照) | ✅ | ✅ | — | — | — |
| [未使用 Dart ファイルの検出](#未使用-dart-ファイル) | ✅ | △ | ✅ | — | — |
| [未使用の pub 依存パッケージの検出](#未使用の-pub-依存パッケージ) | ✅ | — | — | ✅ | — |
| [呼び出し元から渡されない public API の省略可能な引数の検出](#呼び出し元から渡されない-public-api-の省略可能な引数) | ✅ | ✅ | — | — | — |
| [テストからしか使われない public 宣言の検出](#テストからしか使われない-public-宣言) | ✅ | ✅ | — | — | — |
| [l10n 専用の未使用検査](#未使用の翻訳キー) | ✅ | ✅ | ✅ | — | — |
| [ベースラインによる新規指摘だけの報告](#ベースラインによる新規指摘だけの報告) | ✅ | — | — | — | — |
| [不要な除外設定・ベースライン項目の検査](#不要な除外設定ベースライン項目の検査) | ✅ | — | — | — | — |
| 未使用 public 宣言の自動削除 | 対応予定なし | ✅ | — | — | — |

△ は部分対応です。

kareki は、未使用 public 宣言の自動削除機能には対応しない方針です。解析結果を AI エージェントに渡し、指摘を確認したうえで必要な修正を行う方法を推奨します。この運用でクリーンアップの用途を満たせると考えているため、kareki は検出と報告に注力します。[推奨する運用](operations.ja.md#推奨する運用)を参照してください。

## 各機能の説明

### 未使用の public 宣言・メンバー

解析範囲内で利用が確認できない公開クラス、関数、フィールド、メソッドなどを検出します。kareki は、解析の起点から到達できない対象宣言を `unused_element` で報告します。[解析の具体例](how-it-works.ja.md#解析の流れ)を参照してください。

Dart Code Linter のメンバー検査は public / private ともオプションで有効にし、enum の値も対象にします。[CLI][dcl-cli]を参照してください。

### 未使用の private 宣言・メンバー

`unused_element` は private 宣言・メンバーと、private 型に属する public 名のメンバーも検査します。未到達コード内の参照や循環参照だけでは保持しません。通常の起点ファイルでは public 宣言を保持し、private helper は到達できる参照が必要です。明示的な `entry_points.files`、生成ファイル、保守的に扱う条件分岐先はファイル全体を保持します。

到達可能な型の唯一の private コンストラクタは、ライブラリ外からの生成・継承を禁止する目的があるため保持します。private 型の名前なしコンストラクタは型とは別に報告しません。operator とローカル宣言は報告対象外です。`test_only_used` は引き続き public API だけが対象です。

### public enum の未使用値

enum 型自体が使われていても、各値が使われているかを個別に検査します。例えば `Status.active` しか使わない場合、`Status.archived` は未使用の可能性があります。kareki は `unused_element` で判定し、`Status.values` に到達する場合は全値を保持します。[各ルールの判定根拠](how-it-works.ja.md#各ルールが使う根拠)を参照してください。

### 起点から到達できない public 宣言の循環参照

互いに参照し合っていても、`main` などの起点から到達できない公開宣言のまとまりを検出します。kareki では、循環内に参照があるだけでは使用中とはみなしません。[解析方式の違い](#解析方式の違い)を参照してください。

### 未使用 Dart ファイル

別の対象ファイルから import / export / part されておらず、解析の起点でもない Dart ファイルを検出します。kareki の `unused_file` は、ファイル内の宣言への到達可能性とは別に、ファイルへの参照を検査します。[各ルールの判定根拠](how-it-works.ja.md#各ルールが使う根拠)を参照してください。

ciach はファイル内の未使用宣言を報告し、すでに空のファイルは「Empty files」に一覧表示します。この一覧には export だけのファイルは含まれません。`--remove` で未使用宣言を削除した結果、空になったファイルも削除できます。参照されないファイル自体を独立に検査する機能とは異なるため、比較表では部分対応としています。[空ファイルの判定処理][ciach-empty]、[リリースノート][ciach-changelog]

### 未使用の pub 依存パッケージ

`pubspec.yaml` に宣言されていても、利用が確認できない依存パッケージを検出します。kareki の `unused_pub_dependency` は Dart の import だけでなく、対応するアノテーション、ビルド設定、ネイティブプラグイン、アセットからの利用も考慮します。[import 以外の利用](configuration.ja.md#import-以外で使われる依存パッケージ)を参照してください。

### 呼び出し元から渡されない public API の省略可能な引数

対象の呼び出し元が一度も値を指定しない、省略可能な名前付き引数・位置引数を検出します。関数本体で既定値を読んでいても、利用されていない API オプションを見つけられます。kareki の `unused_parameter_optional` は、不明な呼び出し経路が残る引数を報告しません。[省略可能な引数の使用状況](how-it-works.ja.md#省略可能な引数の使用状況)を参照してください。

この検査は「呼び出し元が値を渡すか」を判定します。Dart Code Linter の[本体で読まれない引数の検査][dcl-parameters]や、Dart の[private 宣言向けの検査][dart-parameter]とは対象が異なります。

ciach 0.9.0 も、解析対象の呼び出し元が一度も値を渡さない省略可能な引数を報告します。この指摘は `--remove` でも削除対象になりません。[リリースノート][ciach-changelog]

### テストからしか使われない public 宣言

テストの起点からは到達できても、本番コードの起点からは到達できない公開宣言を検出します。kareki の `test_only_used` は、利用がまったく確認できないコードと、テストだけで使うコードを区別します。[各ルールの判定根拠](how-it-works.ja.md#各ルールが使う根拠)を参照してください。

ciach はテストからしか使われない宣言を test-only として別枠で報告します。`@visibleForTesting` が付いた宣言は報告対象から外し、test-only の指摘は `--remove` でも削除しません。[ciach のレポートの説明][ciach-report]

### 未使用の翻訳キー

kareki の `unused_l10n` は、Flutter 標準 gen-l10n のテンプレート ARB にあるキーを検査します。例えば、解決済みの `l10n.title` 参照があれば `title` を保持し、参照のないキーはテンプレート ARB のキー位置で一度だけ報告します。生成された翻訳実装や delegate の登録だけでは、キーを使用中とみなしません。

ラッパー、別のワークスペースパッケージ、テスト、到達不能な関数本体からの参照も使用とみなします。利用経路が不明な場合は、対象キーを未使用と報告せず、警告付きで保持します。使用・未使用・判定保留のキー数を表示し、判定保留が残る間はベースラインの保存を停止します。[出力と終了コード](cli.ja.md#結果と終了コード)を参照してください。

Flutter Intl／`intl_utils`、`easy_localization`、`slang` は未対応です。[対応する設定](configuration.ja.md#未使用の翻訳キー)を参照してください。

ciach は既定で有効な `--unused-translations` で、`l10n.yaml` が指定する Flutter gen-l10n のテンプレート ARB の未使用メッセージを報告します。ARB の編集は手動で行います。[ciach のオプション][ciach-options]

Dart Code Linter の l10n 検査は Dart クラスのメンバーが対象です。クラス名の既定パターンは `I18n$` で、`AppLocalizations` には `--class-pattern AppLocalizations` を指定します。[設定][dcl-l10n]を参照してください。

### ベースラインによる新規指摘だけの報告

既存の指摘を保存し、次回以降は一致する指摘を報告から除外します。段階的に整理しながら、CI で新しく増えた問題を検出できます。kareki は `--baseline` で読み込み、`--write-baseline` で保存します。[ベースラインの使い方](baseline.ja.md)を参照してください。

### 不要な除外設定・ベースライン項目の検査

対象ファイルや未使用宣言の削除などにより、適用先がなくなった除外設定、抑制コメント、ベースライン項目を検出します。`kareki doctor` はファイルを変更せずに報告しますが、解析が不確かな場合は使用状況に依存する検査を完了できないことがあります。[doctor の検査項目](doctor.ja.md#検査項目)を参照してください。

## 解析方式の違い

kareki は解析の起点から参照をたどるため、相互参照だけが残る public 宣言も検出対象です。ただし、生成コードや設定、動的呼び出しの扱いによって保持される場合があります。ciach も既定で有効な `--transitive` で、未使用の循環参照や、未使用コードからしか参照されない宣言を報告します。Dart Code Linter は参照の有無で判定します。[ciach の推移的な判定処理][ciach-transitive]、[Dart Code Linter の判定処理][dcl-analyzer]

同名宣言の区別やパッケージ横断の参照収集は、ciach も対応しています。これらは kareki だけの利点ではありません。[ciach の実装][ciach-finder]、[モノレポ対応][ciach-readme]

## 使い分けの補足

kareki は public / private の宣言を起点からの到達可能性で検査します。private の指摘は Dart 標準解析と重なる場合がありますが、未到達コード内の参照だけでは使用中とみなしません。型検査や lint のため、`dart analyze` / `flutter analyze` は併用します。[Dart の未使用宣言の診断][dart-unused]

dependency_validator は未使用依存だけでなく、宣言漏れや `dependencies` / `dev_dependencies` の配置間違いも検出します。[dependency_validator の説明][dependency-readme]

速度・誤検出率は比較実測していません。✅ は削除の安全性を保証するものではなく、公開 API や動的呼び出しなどは、指摘の確認と削除後のテストが必要です。

## 比較した版

確認日：2026 年 10 月 10 日。公式ドキュメントとソースに基づく比較です。kareki の l10n と private コード検出の説明は 2026 年 10 月 13 日に更新しました。
ciach 0.9.0 は 2026 年 12 月 28 日に、公式ドキュメントとリリースタグのソースを確認しました。

| ツール | 比較した版 |
|---|---|
| kareki | [latest][kareki-source] |
| [ciach][ciach-repo] | [0.9.0][ciach-readme] |
| [Dart Code Linter][dcl-repo] | [4.4.2][dcl-readme] |
| [dependency_validator][dependency-repo] | [5.1.0][dependency-readme] |
| [Dart 標準解析][dart-unused] | [3.13.3][dart-unused] |

[kareki-source]: https://github.com/ostk0069/kareki/tree/main
[ciach-readme]: https://github.com/leancodepl/ciach/blob/v0.9.0/README.md
[ciach-report]: https://github.com/leancodepl/ciach/blob/v0.9.0/README.md#reading-the-report
[ciach-options]: https://github.com/leancodepl/ciach/blob/v0.9.0/README.md#options
[ciach-changelog]: https://github.com/leancodepl/ciach/blob/v0.9.0/CHANGELOG.md
[ciach-transitive]: https://github.com/leancodepl/ciach/blob/v0.9.0/lib/src/settle/transitive.dart
[ciach-finder]: https://github.com/leancodepl/ciach/blob/v0.9.0/lib/src/finder.dart
[ciach-empty]: https://github.com/leancodepl/ciach/blob/v0.9.0/lib/src/source/directives.dart#L144
[dart-unused]: https://dart.dev/tools/diagnostics/unused_element
[dart-parameter]: https://dart.dev/tools/diagnostics/unused_element_parameter
[dcl-readme]: https://github.com/bancolombia/dart-code-linter/blob/adab62a10144a196cb05bab5d063e4128507f595/README.md
[dcl-cli]: https://github.com/bancolombia/dart-code-linter/blob/adab62a10144a196cb05bab5d063e4128507f595/README.md#cli
[dcl-analyzer]: https://github.com/bancolombia/dart-code-linter/blob/adab62a10144a196cb05bab5d063e4128507f595/lib/src/analyzers/unused_code_analyzer/unused_code_analyzer.dart
[dcl-parameters]: https://github.com/bancolombia/dart-code-linter/blob/adab62a10144a196cb05bab5d063e4128507f595/lib/src/analyzers/lint_analyzer/rules/rules_list/avoid_unused_parameters/visitor.dart
[dcl-l10n]: https://github.com/bancolombia/dart-code-linter/blob/adab62a10144a196cb05bab5d063e4128507f595/lib/src/cli/commands/check_unused_l10n_command.dart
[dependency-readme]: https://github.com/Workiva/dependency_validator/blob/7728cb7f27de46d3fefc515018f54b9aee3a2587/README.md

[ciach-repo]: https://github.com/leancodepl/ciach
[dcl-repo]: https://github.com/bancolombia/dart-code-linter
[dependency-repo]: https://github.com/Workiva/dependency_validator
