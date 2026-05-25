# Lexica

Google スプレッドシートから単語を読み取って学習する、シンプルでミニマルな iOS 単語帳アプリ。

- **対象**: iOS 17+
- **技術**: SwiftUI / SwiftData / AVSpeechSynthesizer

## 開く / ビルド

```bash
open Lexica.xcodeproj
```

Xcode で `Lexica` スキームを選び、シミュレータか実機にビルド。

コマンドラインからの動作確認:

```bash
xcodebuild -project Lexica.xcodeproj -scheme Lexica \
  -destination 'generic/platform=iOS Simulator' \
  -configuration Debug build CODE_SIGNING_ALLOWED=NO
```

実機に入れる場合は Xcode で Signing & Capabilities タブから自分の Apple ID チームを選んでビルド。

## 使い方

### 1. シートを追加する

1. Google スプレッドシートを開き、A 列に英単語、B 列に意味（日本語）を書く。1 行目はヘッダ行として扱われるので自由でよい。
2. メニューから **ファイル → 共有 → ウェブに公開** を選択。
3. 形式を「カンマ区切り(.csv)」にして **公開** ボタンを押す。
4. 表示された URL（`https://docs.google.com/spreadsheets/d/e/.../pub?output=csv`）をコピー。
5. アプリ画面上部の「**Lexica**」をタップしてシートピッカーを開き、「シートを追加」から名前と URL を入力。

### 2. 学習する

- **学習** タブで、出題したい単語の状態を選択（未学習 / 苦手 / うろ覚え / ほぼ覚えた / 完璧 / ランダム）
- 該当する単語からランダムに最大 10 問が出題される
- カードをタップで意味を表示、`✓知ってる` / `✕知らない` で結果記録
- 10 問終わると結果画面が表示され、各単語の状態は手動で上書き可能
- 「次の10問へ」で同じモードを継続

### 3. 単語一覧を見る

- **単語一覧** タブで全単語のステータスを一覧表示
- 上部の Capsule フィルタで状態別に絞り込み
- 各行のステータスはプルダウンでいつでも変更可能

### 4. シートの更新

シートピッカーで各シート右の `⋯` メニュー → **更新** で再 pull（手動同期）。
既存の単語の学習履歴は維持されたまま、意味の差分と新規単語のみ反映される。

## プロジェクト構成

```
Lexica/
├── Lexica.xcodeproj
├── Lexica/
│   ├── LexicaApp.swift           # @main, ModelContainer 設定
│   ├── RootView.swift            # ヘッダー + Tab Switcher
│   ├── Models/                   # SwiftData モデルと共有状態
│   ├── Services/                 # CSV パーサー / 同期 / TTS
│   ├── Features/
│   │   ├── SheetPicker/          # シート選択・追加
│   │   ├── Learning/             # 学習フロー
│   │   └── WordList/             # 単語一覧
│   ├── Theme/                    # 色・フォント・共通バッジ
│   └── Assets.xcassets
└── generate_project.rb           # xcodeproj 再生成スクリプト
```

## .xcodeproj の再生成

ファイル追加・削除をした後に `.xcodeproj` を作り直したい場合:

```bash
GEM_HOME="/opt/homebrew/Cellar/cocoapods/1.16.2_1/libexec" \
  /opt/homebrew/Cellar/ruby/3.4.5/bin/ruby generate_project.rb
```

（Homebrew の cocoapods が入っていれば xcodeproj gem を自動利用）
