# Changelog

## v1.1.0-beta.2

### Bug Fixes
- Antigravity: quotas show again with Antigravity 2.40 and later instead of "Open Antigravity to update" while the app is open. Antigravity moved its local access token from the command line to the process environment, and Quotapus now reads it from either place

---

### 中文說明

**錯誤修正**
- Antigravity：用 Antigravity 2.40 以後的版本時，App 明明開著卻顯示「Open Antigravity to update」，現在會正常顯示額度。Antigravity 把本機存取權杖從命令列參數改放到環境變數，Quotapus 現在兩個地方都會讀

---

**Full Changelog**: [v1.1.0-beta.1...v1.1.0-beta.2](https://github.com/livejiaquan/quotapus/compare/v1.1.0-beta.1...v1.1.0-beta.2)

---

## v1.1.0-beta.1

### New Features
- Claude: each reset in the resets popover shows its name (Full reset, Fable reset), and the confirm card names the reset Anthropic will actually use
- Pricing: Gemini 4 Carbon, Neon, and Hydrogen, plus GPT-6.2 Astra, GPT-6.2 Sol, and GPT-6.1 Terra (including Fast, Ultrafast, and long-context rates)
- Cursor: accounts merged into an X Subscription show their shared credit balance and extra usage

### Bug Fixes
- Claude: plans show Anthropic's new names, Max (was Max 5x) and Ultra (was Max 20x)
- Pricing: GPT-5.6 Sol and Gemini 4 Argon use the standard rates now that their promotions have ended; Gemini 3.8 Flash follows Google's live price, which rises on January 1, 2027
- Pricing: refreshed the bundled offline prices, including Claude Sonnet 5 at its now-standard $2/$10 and Grok 4.20 at xAI's lower $1.25/$2.50; GLM 5.2 now always uses Z.ai's own rate instead of a reseller's
- Codex: sessions older than about a week, which Codex now compresses to `.jsonl.zst`, count toward spend and token history again, on this Mac and on Remote Devices (a remote without zstd support notes the skipped files in the log)
- Antigravity: quotas come only from the running Antigravity app, since Google's terms don't allow other apps to use Antigravity's sign-in; with Antigravity closed the Quota row says to open it

### Chores
- README: a FAQ entry on what each AI company's terms say about apps like Quotapus
- Third-party notices for the bundled open-source libraries (zstd, Sparkle, KeyboardShortcuts)

---

### 中文說明

**新功能**
- Claude：重置彈出視窗的每個重置都會標名稱（Full reset、Fable reset），確認卡片也會寫出 Anthropic 實際會用掉哪一個
- 價格：新增 Gemini 4 Carbon、Neon、Hydrogen，以及 GPT-6.2 Astra、GPT-6.2 Sol、GPT-6.1 Terra（含 Fast、Ultrafast 和長上下文費率）
- Cursor：併入 X Subscription 的帳號會顯示共用的額度餘額和額外用量

**錯誤修正**
- Claude：方案名稱改用 Anthropic 的新名字，Max（原 Max 5x）和 Ultra（原 Max 20x）
- 價格：GPT-5.6 Sol 和 Gemini 4 Argon 的優惠已結束，改用正式價格；Gemini 3.8 Flash 跟著 Google 的即時價格，2027 年 1 月 1 日起會調漲
- 價格：更新內建的離線價格資料，包括 Claude Sonnet 5 改為正式價 $2/$10、Grok 4.20 降價到 $1.25/$2.50；GLM 5.2 固定用 Z.ai 官方價格，不會再抓到轉售商的價格
- Codex：Codex 現在會把一週以前的對話壓縮成 `.jsonl.zst`，這些紀錄在本機和遠端裝置都重新算進花費和 token 紀錄；遠端機器不支援 zstd 時，略過的檔案數會寫進 log
- Antigravity：Google 的條款不允許其他 App 使用 Antigravity 的登入資訊，所以額度只從執行中的 Antigravity 讀取；Antigravity 沒開時，Quota 那一列會提示打開它

**其他**
- README：新增常見問題，說明各家 AI 公司條款對這類 App 的規定
- 新增第三方授權聲明，列出內含的開源函式庫（zstd、Sparkle、KeyboardShortcuts）

---

**Full Changelog**: [v1.0.1...v1.1.0-beta.1](https://github.com/livejiaquan/quotapus/compare/v1.0.1...v1.1.0-beta.1)

---

## v1.0.1

### Bug Fixes
- Models card: the "· 30d" and "· yday" mark now sits on the same line as the model name instead of floating above it
- Remote Devices on Windows: Claude sessions inside very long Claude Desktop folders (past Windows' 260-character path limit) are no longer skipped, so those devices no longer show "no Claude or Codex logs found"
- Remote Devices: the connection check now uses the same file test as the import, so it no longer reports logs the import can't read

### Chores
- Update Sparkle (the updater) to 2.10.1 ([#3](https://github.com/livejiaquan/quotapus/pull/3)) by @dependabot
- Docs: README and Windows notes

---

### 中文說明

**錯誤修正**
- Models 卡片：「· 30d」「· yday」標記現在和模型名稱在同一條基線上，不再飄在上面
- Windows 遠端裝置：Claude Desktop 資料夾名稱很長（路徑超過 Windows 的 260 字元上限）的對話，不再被略過；這類裝置不會再顯示「no Claude or Codex logs found」
- 遠端裝置：新增裝置時的連線檢查改用和匯入相同的檔案判斷，不會再回報匯入讀不到的 log

**其他**
- 更新程式 Sparkle 升到 2.10.1（#3）
- 文件：README 與 Windows 說明

---

**Full Changelog**: [v1.0.0...v1.0.1](https://github.com/livejiaquan/quotapus/compare/v1.0.0...v1.0.1)

---

## v1.0.0

The first stable Quotapus release: an unofficial fork of OpenUsage (synced with upstream 0.7.16-beta.1) that also counts the AI coding usage on your other computers.

### New Features
- Remote Devices: import Claude Code and Codex usage from Linux, Mac, Windows, and Windows + WSL machines over SSH, with a Tailscale machine picker, a WSL distribution picker, and a connection and log check before saving
- Live activity: tokens per minute for this Mac and each connected device, with Tokens, Models, and Spend cards
- Usage From: switch the dashboard between All Devices, This Mac, or one device
- Frosted glass panel with pace on every meter, Last 14 Days, and Top Models
- Extra log folders for archived Claude and Codex history (`~/.quotapus/config.json`)

### Bug Fixes
- Models priced by their own provider first, so Grok, GLM, DeepSeek, and Mistral no longer pick up a reseller's lower rate
- Codex reasoning tokens are no longer counted twice, and copied Codex sessions count once in live speed
- Launch no longer waits behind a Claude Desktop Keychain dialog
- Opening a second copy (for example straight from the DMG) now shows the running Quotapus instead of quitting silently
- SSH imports no longer leak file descriptors, work with Python 3.6+, and explain host, username, and Python errors

### Chores
- Renamed to Quotapus with its own icon; updates come from this repository
- Signed with Quotapus's own certificate: the first launch needs one **Open Anyway** in System Settings → Privacy & Security

---

### 中文說明

Quotapus 的第一個正式版：OpenUsage 的非官方分支（已同步到上游 0.7.16-beta.1），額外會計算你其他電腦上的 AI 程式工具用量。

**新功能**
- 遠端裝置：透過 SSH 匯入 Linux、Mac、Windows、Windows + WSL 電腦上的 Claude Code 和 Codex 用量；可以從 Tailscale 直接選電腦、從清單選 WSL 發行版，儲存前會先檢查連線和有沒有 log
- 即時活動：顯示這台 Mac 和每台已連線裝置每分鐘用了多少 token，另有 Tokens、Models、Spend 三張卡片
- 用量來源切換：首頁可以切換顯示「所有裝置」、「這台 Mac」或「單一裝置」
- 毛玻璃面板，每個用量條都會顯示消耗速度，並加上「最近 14 天」和「熱門模型」
- 可以額外加入封存的 Claude 和 Codex 歷史 log 資料夾（`~/.quotapus/config.json`）

**錯誤修正**
- 計價改為優先用模型原廠的價格，Grok、GLM、DeepSeek、Mistral 不會再被算成轉售商較低的價格
- Codex 的推理 token 不再重複計算；複製出來的同一個 Codex 對話，在即時速度裡只算一次
- 啟動時不會再卡在 Claude Desktop 的鑰匙圈授權視窗
- 已經在執行時再打開一份（例如直接從 DMG 點開），會叫出正在執行的 Quotapus，不會再無聲無息地關掉
- SSH 匯入不再洩漏檔案描述子，支援 Python 3.6 以上，主機、帳號、Python 出錯時會說明原因

**其他**
- 更名為 Quotapus，換上自己的圖示；更新改從本 repo 發佈
- 使用 Quotapus 自己的憑證簽名：第一次打開時，要到「系統設定 → 隱私權與安全性」按一次**強制打開**

## v1.0.0-beta.1

The first Quotapus release: an unofficial fork of OpenUsage (synced with upstream 0.7.16-beta.1) that also counts the AI coding usage on your other computers.

### New Features
- Remote Devices: import Claude Code and Codex usage from Linux, Mac, Windows, and Windows + WSL machines over SSH, with a Tailscale machine picker, a WSL distribution picker, and a connection and log check before saving
- Live activity: tokens per minute for this Mac and each connected device, with Tokens, Models, and Spend cards
- Usage From: switch the dashboard between All Devices, This Mac, or one device
- Frosted glass panel with pace on every meter, Last 14 Days, and Top Models
- Extra log folders for archived Claude and Codex history (`~/.quotapus/config.json`)

### Bug Fixes
- Models priced by their own provider first, so Grok, GLM, DeepSeek, and Mistral no longer pick up a reseller's lower rate
- Codex reasoning tokens are no longer counted twice, and copied Codex sessions count once in live speed
- Launch no longer waits behind a Claude Desktop Keychain dialog
- SSH imports no longer leak file descriptors, work with Python 3.6+, and explain host, username, and Python errors

### Chores
- Renamed to Quotapus with its own icon; updates come from this repository
- Signed with Quotapus's own certificate: the first launch needs one **Open Anyway** in System Settings → Privacy & Security

---

### 中文說明

Quotapus 的第一個版本：OpenUsage 的非官方分支（已同步到上游 0.7.16-beta.1），額外會計算你其他電腦上的 AI 程式工具用量。

**新功能**
- 遠端裝置：透過 SSH 匯入 Linux、Mac、Windows、Windows + WSL 電腦上的 Claude Code 和 Codex 用量；可以從 Tailscale 直接選電腦、從清單選 WSL 發行版，儲存前會先檢查連線和有沒有 log
- 即時活動：顯示這台 Mac 和每台已連線裝置每分鐘用了多少 token，另有 Tokens、Models、Spend 三張卡片
- 用量來源切換：首頁可以切換顯示「所有裝置」、「這台 Mac」或「單一裝置」
- 毛玻璃面板，每個用量條都會顯示消耗速度，並加上「最近 14 天」和「熱門模型」
- 可以額外加入封存的 Claude 和 Codex 歷史 log 資料夾（`~/.quotapus/config.json`）

**錯誤修正**
- 計價改為優先用模型原廠的價格，Grok、GLM、DeepSeek、Mistral 不會再被算成轉售商較低的價格
- Codex 的推理 token 不再重複計算；複製出來的同一個 Codex 對話，在即時速度裡只算一次
- 啟動時不會再卡在 Claude Desktop 的鑰匙圈授權視窗
- SSH 匯入不再洩漏檔案描述子，支援 Python 3.6 以上，主機、帳號、Python 出錯時會說明原因

**其他**
- 更名為 Quotapus，換上自己的圖示；更新改從本 repo 發佈
- 使用 Quotapus 自己的憑證簽名：第一次打開時，要到「系統設定 → 隱私權與安全性」按一次**強制打開**

## Earlier History

Quotapus starts from OpenUsage 0.7.16-beta.1. For changes before the fork, see the [OpenUsage changelog](https://github.com/robinebers/openusage/blob/main/CHANGELOG.md).
