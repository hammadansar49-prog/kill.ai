# Test checklist

Run these in order after `install.bat` and `benchmark.bat`. Tick each one.

- [ ] **GPU is used.** Run `bin\llama\llama-server.exe --list-devices`. It should list `Vulkan0: AMD Radeon RX 580`. After `start.bat`, `logs\main.log` should say `offloaded .../49 layers to GPU`. In Task Manager > GPU, dedicated memory should rise to 5–7 GB.
- [ ] **Server works.** Run `status.bat`: main, autocomplete and embed should all show `running`.
- [ ] **API answers.**
  ```powershell
  Invoke-RestMethod http://127.0.0.1:8080/v1/chat/completions -Method Post -ContentType 'application/json' -Body '{"messages":[{"role":"user","content":"Say hi"}]}' | % { $_.choices[0].message.content }
  ```
- [ ] **Chat works.** In VS Code, `Ctrl+L`, select "Kill AI (Qwen3 Coder 30B)", and ask "what is this project?".
- [ ] **Autocomplete works.** Type `function add(` in a .ts file; a grey suggestion should appear.
- [ ] **Agent edits a file.** In a test repo, in Agent mode: "create hello.ts that exports a greet(name) function". The file should appear.
- [ ] **@codebase works.** Ask "@codebase where is greet defined?"; it should find hello.ts.
- [ ] **Docs search works offline.** Turn off Wi-Fi or unplug the cable. Ask "use search_docs to find how Next.js route handlers work". The answer should cite a `nextjs/...` file.
- [ ] **Aider commits.** In the test repo, run `aider hello.ts` and ask "add a JSDoc comment". Then `git log -1` should show a commit starting with `docs:` or `feat:`. Run `/undo` and check the commit is gone.
- [ ] **Aider doesn't push.** `git status` shows "ahead of origin" and nothing was pushed.
- [ ] **Browser tool works.** Start any dev server (`npm run dev`). Ask "open http://localhost:3000 with the playwright tool, resize to 375x812, take a screenshot, list console errors".
- [ ] **Git tool works.** Ask "use the git tool to show git status for this repo".
- [ ] **Fully offline.** With the network off, repeat chat + autocomplete + docs. All should still work.
- [ ] **Stop works.** Run `stop.bat`, then `status.bat` shows everything stopped and VRAM drops.
