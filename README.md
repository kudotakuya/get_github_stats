# GitHub Commit Statistics

自分のGitHubアカウントの月ごとのコミット数と変更行数を取得するシェルスクリプトです。

## 📦 2つのバージョン

このツールには2つのバージョンがあります：

| バージョン | ファイル名 | 依存 | 認証方法 | おすすめ |
|-----------|-----------|------|---------|---------|
| **curl版** | `github_commit_stats.sh` | curl + jq | 環境変数 | どの環境でも動かしたい |
| **gh CLI版** | `github_commit_stats_gh.sh` | gh CLI + jq | gh auth login | シンプルに使いたい |

### どちらを使うべき？

- **gh CLI版がおすすめ**: 認証が簡単で、コードもシンプル
- **curl版を使う場合**: CI/CDやgh CLIがインストールできない環境

## 機能

- 月ごとのコミット数を集計
- 追加行数、削除行数、純変更行数（追加-削除）を表示
- 過去12ヶ月分のデータをデフォルトで取得（カスタマイズ可能）
- macOS / Linux 両対応
- プライベートリポジトリも含む

## 必要要件

### curl版 (`github_commit_stats.sh`)

- `curl`
- `jq` (JSON処理ツール)

### gh CLI版 (`github_commit_stats_gh.sh`)

- `gh` (GitHub CLI)
- `jq` (JSON処理ツール)

### インストール方法

**jq のインストール:**

```bash
# macOS
brew install jq

# Ubuntu/Debian
sudo apt-get install jq

# CentOS/RHEL
sudo yum install jq
```

**gh CLI のインストール (gh版を使う場合):**

```bash
# macOS
brew install gh

# Ubuntu/Debian
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
sudo apt update
sudo apt install gh

# その他の環境
# https://github.com/cli/cli#installation を参照
```

## セットアップ

### curl版を使う場合

#### 1. GitHub Personal Access Token の作成

1. GitHubにログイン
2. Settings → Developer settings → Personal access tokens → Tokens (classic)
3. "Generate new token" をクリック
4. 以下の権限を付与：
   - `repo` (全てのリポジトリへのアクセス)
   - `read:user` (ユーザー情報の読み取り)
5. トークンをコピー（後で見れなくなるので注意！）

#### 2. 環境変数の設定

トークンを環境変数に設定します：

```bash
export GITHUB_TOKEN="your_personal_access_token_here"
```

永続的に設定する場合は、`~/.bashrc` または `~/.zshrc` に追加：

```bash
echo 'export GITHUB_TOKEN="your_personal_access_token_here"' >> ~/.bashrc
source ~/.bashrc
```

### gh CLI版を使う場合（推奨）

#### GitHub CLI の認証

```bash
gh auth login
```

対話的に認証を進めます：

1. GitHub.com を選択
2. HTTPS を選択
3. ブラウザで認証 または トークンを入力
4. 完了！

認証状態を確認：

```bash
gh auth status
```

## 使い方

### gh CLI版（推奨）

```bash
# 基本的な使い方（過去12ヶ月、個人リポジトリのみ）
./github_commit_stats_gh.sh

# 過去6ヶ月
./github_commit_stats_gh.sh 6

# Organization のリポジトリを集計（lxdesign-inc の例）
./github_commit_stats_gh.sh 12 lxdesign-inc

# デバッグモードで実行（詳細ログを表示）
DEBUG=1 ./github_commit_stats_gh.sh 12 lxdesign-inc
```

**引数:**
- 第1引数: 集計する月数（デフォルト: 12）
- 第2引数: Organization名（省略時は個人リポジトリのみ）

**環境変数:**
- `DEBUG=1`: デバッグモードを有効化（詳細なログを出力）

### curl版

```bash
# 基本的な使い方（過去12ヶ月）
./github_commit_stats.sh

# 過去6ヶ月
./github_commit_stats.sh 6

# 過去24ヶ月
./github_commit_stats.sh 24
```

## 出力例

```
[INFO] GitHub Commit Statistics を開始します...
[SUCCESS] 認証ユーザー: your-username
[SUCCESS] リポジトリ数: 42
[INFO] 過去 12 ヶ月のコミット情報を集計中...

[INFO] [2024-01] を処理中 (2024-01-01T00:00:00Z ~ 2024-01-31T23:59:59Z)...
  リポジトリ: [42/42] your-username/repo-name
[SUCCESS] [2024-01] 完了: 45 コミット

...

[SUCCESS] 集計完了！

======================================================================
月         | コミット数 |     追加行数 |     削除行数 |   純変更行数
======================================================================
2024-01    |         45 |         3420 |         1250 |         2170
2024-02    |         38 |         2890 |          980 |         1910
2024-03    |         52 |         4120 |         1580 |         2540
...
======================================================================
```

## トラブルシューティング

### 共通エラー

#### エラー: "必要なコマンドが見つかりません: jq"

`jq` コマンドがインストールされていません。上記の「必要要件」セクションを参照してインストールしてください。

```bash
# macOS
brew install jq

# Ubuntu/Debian
sudo apt-get install jq
```

#### エラー: "必要なコマンドが見つかりません: gh"

`gh` コマンドがインストールされていません（gh CLI版を使う場合）。

```bash
# macOS
brew install gh

# その他
# https://github.com/cli/cli#installation を参照
```

### curl版のエラー

#### エラー: "GITHUB_TOKEN 環境変数が設定されていません"

環境変数 `GITHUB_TOKEN` が設定されていません。セットアップ手順を確認してください。

```bash
export GITHUB_TOKEN="your_token"
```

#### エラー: "認証に失敗しました"

Personal Access Tokenが無効です。以下を確認してください：

- トークンが正しくコピーされているか
- トークンの有効期限が切れていないか
- 必要な権限（`repo`, `read:user`）が付与されているか

### gh CLI版のエラー

#### エラー: "GitHub CLI が認証されていません"

GitHub CLIが認証されていません。以下のコマンドで認証してください：

```bash
gh auth login
```

### API制限関連

#### エラー: "API レート制限に達しました"

GitHub APIのレート制限（5000リクエスト/時）に達しました。しばらく待ってから再試行してください。

レート制限の状況は以下で確認できます：

```bash
# curl版
curl -H "Authorization: token $GITHUB_TOKEN" https://api.github.com/rate_limit

# gh CLI版
gh api rate_limit
```

## 注意事項

- **実行時間**: リポジトリ数とコミット数が多い場合、実行に時間がかかります
- **API制限**: 大量のコミットがある場合、API レート制限に注意してください
- **プライベートリポジトリ**: Personal Access Tokenに `repo` 権限が必要です

## ライセンス

MIT License

