# Kill AI — offline coding assistant

Runs on your own PC (RX 580 via Vulkan, i7-4790, 16/32 GB RAM). No cloud, no API costs.

| Part | What it does |
|---|---|
| llama.cpp (Vulkan) | Runs the models. API at `http://127.0.0.1:8080/v1` |
| Qwen3-Coder-30B-A3B | Main brain (chat, agent, Aider) — port 8080 |
| Qwen2.5-Coder-1.5B | Tab autocomplete — port 8081 |
| nomic-embed-text | Codebase search index — port 8082 |
| Qwen2.5-Coder-7B (optional) | Fast mode, replaces the 30B on port 8080 |
| Continue (VS Code) | Chat, agent, inline edit, autocomplete, @codebase |
| Aider | Git work in the terminal, auto-commits |
| MCP tools | offline docs, git, Playwright (Edge), filesystem (per project), web search (off) |

## Why the plan changed a little (hardware limits)

- **Folder location:** D: has only ~9 GB free; the models need ~17 GB. This folder lives on I: (118 GB free). You can move the whole folder anywhere — scripts use their own location.
- **Autocomplete uses 1.5B, not 7B:** the 30B already fills most of the 8 GB of VRAM. The 7B (4.7 GB) can't sit next to it, so the 7B is a separate **fast mode** (`start-fast.bat`) that you use instead of the 30B.
- **Speed:** DDR3 + an older CPU means roughly 5–15 tokens/sec for writing and slow reading of long prompts. Big agent tasks with lots of files can take minutes per step. Keep tasks small, or use fast mode for small fixes.
- **16 GB RAM is tight** for the 30B (Q3_K_M, ~14 GB). Close Chrome and games while using it. 32 GB fixes this.

## Install (one time)

1. Update the AMD Adrenalin driver (it provides Vulkan).
2. Double-click **`install.bat`**. It will:
   - check the GPU and Vulkan
   - offer to install missing Git / Node.js / Python with winget (Python is missing on your PC now — after it installs, close the window and run `install.bat` again)
   - download llama.cpp (Vulkan), the models for your RAM, Aider, the MCP tools, the offline docs and the Continue extension
   - write configs to `%USERPROFILE%\.continue\config.yaml` and `%USERPROFILE%\.aider.conf.yml` (old ones are saved as `.bak`)
3. Double-click **`benchmark.bat`** once. It finds the fastest `n_cpu_moe` value that fits in VRAM and saves it.

Download size: about 16 GB, plus ~5 GB if you take the optional 7B.

## Daily use

1. **`start.bat`** — wait for "ready" (the 30B takes about 1–2 minutes to load).
2. Open your project in VS Code, then open the Continue panel (`Ctrl+L`).
3. Type a task, for example *"fix the navbar on mobile"*, in **Agent** mode.
4. **`stop.bat`** when done, to free RAM and VRAM.

Other launchers:
- `start-fast.bat` — 7B fast mode instead of the 30B
- `status.bat` — what's running, RAM/VRAM use, speed
- `update.bat` — new llama.cpp (rolls back automatically if it fails)

### Setting up a repo (once per project)

```powershell
git clone https://github.com/you/your-repo C:\code\your-repo
```
```powershell
.\add-project.bat "C:\code\your-repo"
```
This adds `.continuerules` (fill in your stack and commands), gives the filesystem tool access to **that folder only**, and adds `.env` to `.gitignore`.

### In VS Code (Continue)
- **Chat / Agent:** `Ctrl+L`. Agent mode can read and edit files and run commands; it asks before running terminal commands.
- **Inline edit:** select code, press `Ctrl+I`, type "refactor this".
- **Autocomplete:** just type; `Tab` accepts.
- **@codebase:** search the whole project (the first index takes a few minutes).
- **Docs:** ask "check the Next.js docs for server actions". The agent calls the `search_docs` tool, which works offline.
- **Browser test:** "open http://localhost:3000, screenshot at 375px and 1280px wide, list console errors".

### In the terminal (Aider)
```powershell
cd C:\code\your-repo
```
```powershell
aider src\components\Navbar.tsx
```
- Each change is auto-committed with a `feat:`/`fix:` style message.
- `/undo` reverts the last Aider commit.
- New branch: `/git checkout -b feature/login`
- Aider never runs `git push`. You push yourself when you're happy.

## Offline docs
Downloaded to `docs\` (Next.js, React, TypeScript, Tailwind, Node.js, Prisma, Electron) — latest version. To match your project's version, set `"ref"` in `configs\docs-sources.json` (for example `"v15.5.0"` for Next.js) and run:
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\get-docs.ps1
```

## Web search (optional, off)
Set `"web_search": true` in `config.json`, then run `scripts\write-configs.ps1`. It only works when you are online.

## Upgrading to 32 GB RAM
Nothing to edit: `"quant": "auto"` picks Q4_K_M when it sees 32 GB. Run `install.bat` (downloads Q4_K_M, ~18.7 GB) and then `benchmark.bat`. You can delete the old Q3_K_M file from `models\` afterwards.

## Fine-tuning on your own code (optional)
See `finetune\`:
1. `python finetune\collect_dataset.py C:\code\repo1 C:\code\repo2 --out dataset.jsonl` — skips `.env`, keys, `node_modules` and build folders. **Open the file and check it before uploading.**
2. Open `finetune_unsloth.ipynb` in Google Colab (T4 GPU) or Kaggle, upload `dataset.jsonl`, and run all cells.
3. Download `my-coder-Q4_K_M.gguf` into `models\`, set `fast.file` in `config.json` to its name, and run `start-fast.bat`.

Note: uploading to Colab sends your code to Google. If that's not OK, skip fine-tuning; the base model is already strong.

## Troubleshooting

| Problem | Fix |
|---|---|
| **Vulkan not detected** / runs on CPU | Update the AMD Adrenalin driver. Run `vulkaninfo --summary`; it must list the RX 580. `bin\llama\llama-server.exe --list-devices` should show `Vulkan0`. If the Intel HD 4600 shows up as well, that's fine — llama.cpp picks the Radeon. |
| **Out of memory / server FAILED** | Read `logs\main.log`. VRAM: raise `main.n_cpu_moe` in `config.json` (+4) or run `benchmark.bat`. RAM: close apps, lower `main.ctx` to `16384`. |
| **Slow** | Run `benchmark.bat`. Lower `ctx`. Use `start-fast.bat` for small tasks. Keep the models on an SSD (I: is fine if it's an SSD; on an HDD only loading is slower). |
| **Continue shows no models** | Run `start.bat` first, then Reload Window in VS Code. Check `%USERPROFILE%\.continue\config.yaml`. |
| **Tool calls fail / weird output** | Use the 30B (the 1.5B can't do tools). Make sure `--jinja` is in the logs command line. Update with `update.bat`. |
| **Aider: "not a git repo"** | `git init` in the project. |
| **Flash-attention error in log** | Set `main.flash_attn` to `"off"` and `kv_cache_type` to `"f16"`. |

## Files

```
LocalAI\
  install.bat start.bat start-fast.bat stop.bat status.bat update.bat benchmark.bat add-project.bat
  config.json           all settings (ports, models, context, n_cpu_moe)
  system-prompt.md      the assistant's rules (used by Continue and Aider)
  scripts\              PowerShell behind the .bat files
  configs\              docs sources list
  mcp\docs-server\      offline docs search tool
  templates\            .continuerules for each repo
  finetune\             dataset script + Colab notebook
  TEST-CHECKLIST.md
  bin\ models\ docs\ logs\ run\   created by install
```
