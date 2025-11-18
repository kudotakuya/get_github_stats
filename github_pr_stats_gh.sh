#!/bin/bash

#####################################################################
# GitHub Monthly PR Statistics (gh CLI version)
#
# Description:
#   全員が作成したマージ済みPRの月ごとの件数と変更行数を取得
#   作成者別の内訳も表示
#   GitHub CLI (gh) を使用
#
# Requirements:
#   - gh (GitHub CLI)
#   - jq
#
# Usage:
#   gh auth login  # 初回のみ
#   ./github_pr_stats_gh.sh [months] [org]
#
# Arguments:
#   months: 集計する月数（デフォルト: 12）
#   org: Organization名（指定した場合、そのOrgのリポジトリのみ集計）
#
# Environment:
#   DEBUG=1: デバッグモードを有効化
#####################################################################

set -euo pipefail

# 設定
MONTHS=${1:-12}
ORG=${2:-}

# 色設定
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

#####################################################################
# ヘルパー関数
#####################################################################

# エラーメッセージを出力して終了
error_exit() {
    echo -e "${RED}Error: $1${NC}" >&2
    exit 1
}

# 情報メッセージを出力
info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

# 成功メッセージを出力
success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

# 警告メッセージを出力
warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

# デバッグメッセージを出力
debug() {
    if [ "${DEBUG:-0}" = "1" ]; then
        echo -e "${YELLOW}[DEBUG]${NC} $1" >&2
    fi
}

# 必須コマンドの存在確認
check_requirements() {
    local missing_commands=()

    for cmd in gh jq; do
        if ! command -v "$cmd" &> /dev/null; then
            missing_commands+=("$cmd")
        fi
    done

    if [ ${#missing_commands[@]} -ne 0 ]; then
        error_exit "必要なコマンドが見つかりません: ${missing_commands[*]}\n\nインストール方法:\n  gh: https://cli.github.com/\n  jq: brew install jq (macOS) / apt install jq (Linux)"
    fi
}

# GitHub CLI 認証確認
check_auth() {
    if ! gh auth status &> /dev/null; then
        error_exit "GitHub CLI が認証されていません。\n以下のコマンドで認証してください:\n  gh auth login"
    fi
}

# 日付コマンドの種類を判定
detect_date_command() {
    if date -v-1d &>/dev/null 2>&1; then
        echo "BSD"
    else
        echo "GNU"
    fi
}

# 月の開始日と終了日を取得（macOS/Linux互換）
get_month_range() {
    local months_ago="$1"
    local date_type=$(detect_date_command)

    if [ "$date_type" = "BSD" ]; then
        # macOS (BSD date)
        local start_date=$(date -u -v-${months_ago}m -v1d +%Y-%m-%dT00:00:00Z)
        local end_date=$(date -u -v-${months_ago}m -v1d -v+1m -v-1d +%Y-%m-%dT23:59:59Z)
    else
        # Linux (GNU date)
        local target_month=$(date -u -d "$months_ago months ago" +%Y-%m)
        local start_date="${target_month}-01T00:00:00Z"
        local next_month=$(date -u -d "${target_month}-01 +1 month" +%Y-%m)
        local end_date=$(date -u -d "${next_month}-01 -1 day" +%Y-%m-%d)T23:59:59Z
    fi

    echo "$start_date|$end_date"
}

# 月のラベルを取得（macOS/Linux互換）
get_month_label() {
    local months_ago="$1"
    local date_type=$(detect_date_command)

    if [ "$date_type" = "BSD" ]; then
        date -u -v-${months_ago}m +%Y-%m
    else
        date -u -d "$months_ago months ago" +%Y-%m
    fi
}

#####################################################################
# メイン処理
#####################################################################

# クリーンアップ処理
cleanup() {
    if [ -n "${TEMP_DIR:-}" ] && [ -d "$TEMP_DIR" ]; then
        rm -rf "$TEMP_DIR"
    fi
}

# 終了時にクリーンアップを実行
trap cleanup EXIT

main() {
    info "GitHub PR Statistics (gh CLI版) を開始します..."

    # 事前チェック
    check_requirements
    check_auth

    # 安全な一時ディレクトリを作成
    TEMP_DIR=$(mktemp -d)
    local final_stats_file="$TEMP_DIR/final_stats.txt"

    # 認証ユーザー取得
    local username=$(gh api user --jq '.login')
    success "認証ユーザー: $username"
    debug "認証ユーザー名: $username"

    # リポジトリ一覧取得（ページネーション対応）
    local repos
    if [ -n "$ORG" ]; then
        info "Organization '$ORG' のリポジトリ一覧を取得中..."
        debug "APIエンドポイント: orgs/$ORG/repos"

        # まずAPI呼び出しのレスポンスを確認
        local api_response=$(gh api --paginate "orgs/$ORG/repos" 2>/dev/null)
        if [ $? -ne 0 ]; then
            error_exit "Organization '$ORG' のリポジトリ取得に失敗しました。\n存在しないOrganization、またはアクセス権限がない可能性があります。"
        fi

        debug "APIレスポンス（最初の500文字）: ${api_response:0:500}"

        # full_nameを抽出
        repos=$(echo "$api_response" | jq -r '.[].full_name' 2>/dev/null)
        if [ -z "$repos" ]; then
            # もしfull_nameが取れなければ、name単体を試す
            debug "full_nameが取得できませんでした。nameを使用します..."
            local names=$(echo "$api_response" | jq -r '.[].name' 2>/dev/null)
            # nameの前にorgを付ける
            repos=$(echo "$names" | while read name; do echo "$ORG/$name"; done)
        fi
    else
        info "個人リポジトリ一覧を取得中..."
        debug "APIエンドポイント: user/repos"
        repos=$(gh api --paginate user/repos --jq '.[] | select(.owner.login == "'"$username"'") | .full_name')
    fi

    # 配列に変換（改行区切り）- Bash 3.x 互換
    local repo_array=()
    while IFS= read -r line; do
        if [ -n "$line" ]; then
            repo_array+=("$line")
        fi
    done <<< "$repos"
    local repo_count=${#repo_array[@]}

    if [ -n "$ORG" ]; then
        success "Organization '$ORG' のリポジトリ数: $repo_count"
    else
        success "個人リポジトリ数: $repo_count"
    fi
    debug "リポジトリリスト（最初の5件）:"
    if [ "${DEBUG:-0}" = "1" ]; then
        for i in {0..4}; do
            if [ $i -lt $repo_count ]; then
                debug "  [$i] ${repo_array[$i]}"
            fi
        done
    fi

    if [ "$repo_count" -eq 0 ]; then
        warn "リポジトリが見つかりませんでした。"
        exit 0
    fi

    # 各月を処理
    info "過去 $MONTHS ヶ月のマージ済みPR情報を集計中..."
    echo ""

    for ((i=MONTHS-1; i>=0; i--)); do
        local month_label=$(get_month_label $i)
        local range=$(get_month_range $i)
        local since=$(echo "$range" | cut -d'|' -f1)
        local until=$(echo "$range" | cut -d'|' -f2)

        local month_stats_file="$TEMP_DIR/stats_${month_label}.txt"

        info "[$month_label] を処理中 ($since ~ $until)..."

        # 各リポジトリを処理
        local repo_index=0
        for repo_name in "${repo_array[@]}"; do
            repo_index=$((repo_index + 1))
            echo -ne "\r  リポジトリ: [$repo_index/$repo_count] $repo_name                              " >&2
            debug "リポジトリ処理中: $repo_name"

            # マージ済みPR一覧取得（ページネーション対応）
            debug "PR一覧取得中: /repos/$repo_name/pulls?state=closed"
            local prs=$(gh api --paginate "/repos/$repo_name/pulls?state=closed&per_page=100" 2>/dev/null || echo "[]")

            # PR総数を取得
            local total_prs=$(echo "$prs" | jq 'length' 2>/dev/null || echo "0")
            debug "  取得したPR総数（closed状態）: $total_prs"

            # PRをフィルタリング
            # 1. merged_at が null でない（マージ済み）
            # 2. merged_at が期間内
            # 3. 全員のPRを対象（作成者フィルタなし）
            local filtered_prs=$(echo "$prs" | jq -r --arg since "$since" --arg until "$until" '
                .[] |
                select(.merged_at != null) |
                select(.merged_at >= $since and .merged_at <= $until) |
                "\(.number)|\(.user.login)"
            ' 2>/dev/null || echo "")

            local pr_count=$(echo "$filtered_prs" | grep -c . || echo "0")
            debug "  フィルタ後のPR数（全員のマージ済みPR）: $pr_count"

            if [ -n "$filtered_prs" ] && [ "$pr_count" -gt 0 ]; then
                # 各PRの統計を取得
                local pr_index=0
                while IFS='|' read -r pr_number pr_author; do
                    if [ -n "$pr_number" ]; then
                        pr_index=$((pr_index + 1))
                        echo -ne "\r  リポジトリ: [$repo_index/$repo_count] $repo_name → PR: [$pr_index/$pr_count]        " >&2
                        debug "    PR詳細取得: #$pr_number by $pr_author"

                        # PR詳細を取得
                        local pr_detail=$(gh api "/repos/$repo_name/pulls/$pr_number" --jq '{additions: .additions, deletions: .deletions, merged_at: .merged_at, base: .base.ref, head: .head.ref, user: .user.login}' 2>/dev/null || echo '{"additions":0,"deletions":0,"merged_at":null,"base":"","head":"","user":""}')

                        local additions=$(echo "$pr_detail" | jq -r '.additions // 0')
                        local deletions=$(echo "$pr_detail" | jq -r '.deletions // 0')
                        local merged_at=$(echo "$pr_detail" | jq -r '.merged_at // ""')
                        local base_branch=$(echo "$pr_detail" | jq -r '.base // ""')
                        local head_branch=$(echo "$pr_detail" | jq -r '.head // ""')
                        local pr_user=$(echo "$pr_detail" | jq -r '.user // ""')

                        debug "      PR #$pr_number: base=$base_branch, head=$head_branch, user=$pr_user, merged_at=$merged_at"
                        debug "      追加: $additions, 削除: $deletions"

                        # ブランチ条件によるフィルタリング
                        local should_count=false

                        # 条件1: main または develop へのPR かつ head が topic/* 以外
                        if [[ "$base_branch" == "main" || "$base_branch" == "develop" ]]; then
                            if [[ ! "$head_branch" =~ ^topic/ ]]; then
                                should_count=true
                                debug "      → 集計対象: main/develop へのPR (head は topic/* 以外)"
                            else
                                debug "      → 集計対象外: topic/* から main/develop へのPR"
                            fi
                        # 条件2: topic/* へのPR (head は問わず)
                        elif [[ "$base_branch" =~ ^topic/ ]]; then
                            should_count=true
                            debug "      → 集計対象: topic/* へのPR"
                        else
                            debug "      → 集計対象外: その他のブランチパターン"
                        fi

                        # 統計を保存（作成者情報も含める）
                        if [ "$should_count" = true ]; then
                            echo "$additions $deletions $pr_user" >> "$month_stats_file"
                        fi
                    fi
                done <<< "$filtered_prs"
            fi
        done

        echo "" # 改行

        # 月ごとの統計を計算
        local total_prs=0
        local total_additions=0
        local total_deletions=0

        # 作成者別統計用の一時ディレクトリ
        local author_stats_dir="$TEMP_DIR/authors_${month_label}"
        mkdir -p "$author_stats_dir"

        if [ -f "$month_stats_file" ]; then
            while read -r line; do
                local adds=$(echo "$line" | awk '{print $1}')
                local dels=$(echo "$line" | awk '{print $2}')
                local author=$(echo "$line" | awk '{print $3}')

                total_additions=$((total_additions + adds))
                total_deletions=$((total_deletions + dels))
                total_prs=$((total_prs + 1))

                # 作成者別に集計
                if [ -n "$author" ]; then
                    local author_file="$author_stats_dir/${author}.txt"
                    echo "$adds $dels" >> "$author_file"
                fi
            done < "$month_stats_file"
        fi

        local net_change=$((total_additions - total_deletions))

        # 結果を保存（月|総PR数|総追加|総削除|純変更）
        echo "$month_label|$total_prs|$total_additions|$total_deletions|$net_change" >> "$final_stats_file"

        # 作成者別統計を保存
        local author_stats_file="$TEMP_DIR/author_stats_${month_label}.txt"
        for author_file in "$author_stats_dir"/*.txt; do
            if [ -f "$author_file" ]; then
                local author_name=$(basename "$author_file" .txt)
                local author_prs=0
                local author_additions=0
                local author_deletions=0

                while read -r line; do
                    local adds=$(echo "$line" | awk '{print $1}')
                    local dels=$(echo "$line" | awk '{print $2}')
                    author_additions=$((author_additions + adds))
                    author_deletions=$((author_deletions + dels))
                    author_prs=$((author_prs + 1))
                done < "$author_file"

                local author_net=$((author_additions - author_deletions))
                echo "$author_name|$author_prs|$author_additions|$author_deletions|$author_net" >> "$author_stats_file"
            fi
        done

        success "[$month_label] 完了: $total_prs マージ済みPR"
    done

    echo ""
    success "集計完了！"
    echo ""

    # 結果を表示
    echo "======================================================================"
    printf "%-10s | %10s | %12s | %12s | %12s\n" "月" "PR数" "追加行数" "削除行数" "純変更行数"
    echo "======================================================================"

    if [ -f "$final_stats_file" ]; then
        while IFS='|' read -r month prs additions deletions net; do
            printf "%-10s | %10d | %12d | %12d | %12d\n" "$month" "$prs" "$additions" "$deletions" "$net"

            # 作成者別内訳を表示
            local author_stats_file="$TEMP_DIR/author_stats_${month}.txt"
            if [ -f "$author_stats_file" ]; then
                echo ""
                echo "  【作成者別内訳】"

                # 作成者をPR数でソート（降順）
                sort -t'|' -k2 -nr "$author_stats_file" | while IFS='|' read -r author author_prs author_adds author_dels author_net; do
                    printf "    - %-20s: %3d PR (追加: %6d, 削除: %6d, 純変更: %6d)\n" \
                        "$author" "$author_prs" "$author_adds" "$author_dels" "$author_net"
                done
                echo ""
            fi
            echo "----------------------------------------------------------------------"
        done < "$final_stats_file"
    fi

    echo "======================================================================"
}

# スクリプト実行
main
