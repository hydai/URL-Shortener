# URL-Shortener
URL 縮網址服務，以方便管理自己的演講投影片與其他需要分享的資料，受 https://github.com/sitcon-tw/URL-Shortener 啟發

## 新增短網址

1. 複製 `_redirects/template.md` 為 `_redirects/<slug>.md`。slug 是網址 `https://url.hyd.ai/<slug>/` 的路徑，只能用小寫英文字母與數字，單字之間可用一個連字號。
2. 在檔案開頭的兩行 `---` 之間填寫 YAML 欄位。`title` 與 `description` 是分享時的預覽標題與描述，`redirect_to` 必須是完整的 HTTP 或 HTTPS 網址。hyd.ai 路徑要以 `/` 結尾。
3. push 到 `main`，GitHub Actions 會先驗證所有 entry 再部署。

既有的大小寫混合短網址會保留原路徑，同時產生全小寫別名。例如 `/COSCUP2024/` 和 `/coscup2024/` 會直接前往同一份投影片。請勿另外建立同名的小寫檔案。

交給 AI agent 做的話，直接說「幫我加一個短網址 ... 指到 ...」即可，Claude Code 與 Codex 都會使用 `.agents/skills/add-redirect/` 的 skill 走同樣的流程。

## 本機檢查

先用 Ruby 版本管理工具選擇 `.ruby-version` 指定的版本，再執行以下指令。驗證與測試不會連線到目標網站。

```bash
bundle install
ruby .github/scripts/test_redirects.rb
.github/scripts/validate-redirects.sh
bundle exec jekyll build --strict_front_matter
.github/scripts/validate-redirects.sh --built
```

## 目標網址檢查

GitHub Actions 的 `Check redirect targets` 會在每月 5 日 03:17 UTC 檢查外部網址，也可手動執行。它與部署分開，外部網站暫時無法連線時不會阻擋發布。

本機可執行 `ruby .github/scripts/check-targets.rb`。腳本會用 curl 跟隨重新導向，HEAD 未收到 2xx 時再用 GET 確認。若仍失敗，會列出短網址並以非零狀態結束。檢查僅確認 HTTP 回應，不檢查投影片內容或分享權限。
