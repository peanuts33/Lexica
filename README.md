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

#### 内蔵の「基本単語」を使う

シートピッカーの **「基本単語」を追加** で、アプリに同梱した約 6,500 語（`Lexica/Resources/BasicWords.csv`）のシートを作れます。通信は不要です。

### 2. 学習する

- **学習** タブで、出題したい単語の状態を選択（未学習 / 苦手 / うろ覚え / ほぼ覚えた / 完璧 / ランダム）
- 該当する単語からランダムに最大 10 問が出題される
- カードをタップで意味を表示、`✓知ってる` / `✕知らない` で結果記録
- 裏面には発音記号を表示し、強く読む母音字を色付きで示す。品詞で読みが変わる語（record など）は「名 / 動」の両方を表示
- 内蔵「基本単語」のカードは、裏面に例文と和訳も表示（`Lexica/Resources/Examples.tsv`、1語につき1文）
- 10 問終わると結果画面が表示され、各単語の状態は手動で上書き可能
- 「次の10問へ」で同じモードを継続

### 3. 単語一覧を見る

- **単語一覧** タブで全単語のステータスを一覧表示
- 上部の Capsule フィルタで状態別に絞り込み
- 各行のステータスはプルダウンでいつでも変更可能

### 4. シートの更新

シートピッカーで各シート右の `⋯` メニュー → **更新** で再 pull（手動同期）。
既存の単語の学習履歴は維持されたまま、意味の差分と新規単語のみ反映される。

### 5. Share Extension で単語を直接追加

Safari / ニュース / Kindle 等で読んでいる時に分からない英単語を選択 → **共有メニュー** → **Lexica** で、その場で単語を追加できます。

- 英語: 選択したテキストが自動で入る（編集可）
- シート: 追加先を選択（前回選んだシートがデフォルト）
- 日本語: **「翻訳する」** ボタンで Apple オンデバイス翻訳が下書きを生成 (iOS 18+)、**「辞書で見る」** ボタンで iOS 標準辞書を参照可
- **保存** タップで本体アプリに追加

#### 初回セットアップ（一度だけ）

`open Lexica.xcodeproj` 後、Xcode 上で以下を設定:

1. **本体ターゲット**: `Lexica` を選択 → **Signing & Capabilities** タブ
   - Team: 自分の Apple ID
   - **`+ Capability`** → **App Groups** を追加
   - グループ `group.com.tomoki.lexica` を作成（チェックボックスON）

2. **拡張ターゲット**: `LexicaShare` を選択 → **Signing & Capabilities** タブ
   - Team: 同じ Apple ID
   - **App Groups** に同じ `group.com.tomoki.lexica` を選択（既存から選ぶ）

3. iPhone にビルド & インストール → Safari で英単語選択 → 共有 → スクロールして "Lexica" → タップ

> ⚠️ 無料 Apple Developer アカウントの場合、本体・拡張ともに 7 日でビルド期限切れ。期限後は再ビルドで延長。

## プロジェクト構成

```
Lexica/
├── Lexica.xcodeproj
├── Lexica/                              # 本体アプリ
│   ├── LexicaApp.swift
│   ├── RootView.swift
│   ├── Lexica.entitlements              # App Group
│   ├── Models/                          # SwiftData + 共有ヘルパー
│   ├── Services/
│   ├── Features/
│   ├── Resources/                       # 内蔵単語リスト (CSV)、発音辞書
│   ├── Theme/
│   └── Assets.xcassets
├── LexicaShare/                         # Share Extension
│   ├── ShareViewController.swift
│   ├── ShareEntryView.swift
│   ├── TranslationHelper.swift
│   ├── Info.plist
│   └── LexicaShare.entitlements
└── generate_project.rb                  # xcodeproj 再生成スクリプト
```

## .xcodeproj の再生成

ファイル追加・削除をした後に `.xcodeproj` を作り直したい場合:

```bash
GEM_HOME="/opt/homebrew/Cellar/cocoapods/1.16.2_1/libexec" \
  /opt/homebrew/Cellar/ruby/3.4.5/bin/ruby generate_project.rb
```

（Homebrew の cocoapods が入っていれば xcodeproj gem を自動利用）

## 発音データについて

アクセント表示には [CMU Pronouncing Dictionary](https://github.com/cmusphinx/cmudict)（米音）を使っています。

- `Lexica/Resources/Pronunciations.txt`: CMU 辞書を単語順に並べ替え、基本単語のうち未収録の約 55 語を書き足したもの
- `Lexica/Resources/PronunciationOverrides.tsv`: 基本単語のうち、品詞で読みが変わる語の意味ごとの読み
- ライセンス: `Lexica/Resources/CMUDict-LICENSE.txt`（BSD 形式。Copyright (C) 1993-2015 Carnegie Mellon University）
