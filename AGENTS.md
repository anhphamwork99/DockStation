# Agents — Lessons Learned & Execution Guide

> Tài liệu này chứa các bài học kinh nghiệm từ quá trình thực thi dự án.
> Mọi agent mới bắt đầu conversation **phải đọc file này** trước khi thực thi bất kỳ task nào.

*Last updated: 2026-02-27*

---

## 1. Swift / macOS Runtime

### 1.1 Foundation Process: Pipe Buffer Deadlock

```swift
// ❌ WRONG — Deadlock khi output > 64KB pipe buffer
let process = Process()
let pipe = Pipe()
process.standardOutput = pipe
try process.run()
process.waitUntilExit()                                    // ← BLOCKS
let data = pipe.fileHandleForReading.readDataToEndOfFile()  // ← Never reached

// ✅ CORRECT — Luôn đọc pipe TRƯỚC khi wait
let process = Process()
let pipe = Pipe()
process.standardOutput = pipe
try process.run()
let data = pipe.fileHandleForReading.readDataToEndOfFile()  // ← Read FIRST
process.waitUntilExit()                                     // ← Then wait
```

**Root Cause (Phase 14 — MCP Monitoring):**
- Agent copy pattern từ PortScanner (`lsof` output ~2KB) sang MCPMonitor (`ps -eo pid,args` output ~176KB).
- macOS pipe buffer = 64KB. Khi child process output > 64KB, nó block writing. Parent đang `waitUntilExit()` → deadlock vĩnh viễn.
- **Fix:** LUÔN đọc pipe trước wait, bất kể output size dự kiến. Không có ngoại lệ.

---

## 2. Execution Process

### 2.1 Runtime Verification — "Build Succeeded" ≠ "Feature Works"

```
// ❌ WRONG
Implement feature → xcodebuild → ✅ BUILD SUCCEEDED → commit → done

// ✅ CORRECT
Implement feature → xcodebuild → chạy app → verify behavior thực tế → commit
```

**Root Cause (Phase 14 — MCP Monitoring):**
- Agent build thành công nhưng KHÔNG mở app verify. Dashboard trắng (0 services) — bug hiển nhiên nếu ai đó mở app.
- 3 bugs (pipe deadlock, bookmark collision, wrong status) đều bị bắt ngay nếu Agent chạy app 1 lần.
- **Fix:** Sau mỗi phase có runtime dependencies (process spawning, file I/O, network), Agent PHẢI chạy app và verify behavior. Build success chỉ có nghĩa "no compile errors".

---

## 3. Architecture / Design

### 3.1 Impact Analysis cho Sentinel Values và Entity Types mới

```
// ❌ WRONG — Thêm entity mới → chỉ test features MỚI
ServiceInfo(port: 0, ...)  // MCP service, port=0
// → Không ai check toggleBookmark(port: 0) sẽ collision cho 8 services

// ✅ CORRECT — Introduce giá trị mới → grep ALL usages → verify từng cái
$ grep -rn "\.port" --include="*.swift" | grep -v test
// → Phát hiện: toggleBookmark(port:), isBookmarked(port:), killedServices[port]
// → Fix collision TRƯỚC khi ship
```

**Root Cause (Phase 12→14 — Bookmarks + MCP):**
- Phase 12 thiết kế bookmark dùng `port` làm unique key. Phase 14 thêm MCP services với `port=0` (sentinel value).
- Agent focus vào scope Phase 14 (new features) mà không backward-check existing features.
- **Fix:** Khi introduce sentinel value (`0`, `-1`, `""`, `nil`) hoặc entity type mới vào existing model, PHẢI grep tất cả usages của field đó và verify behavior với giá trị mới.

### 3.2 Process Matching — Verify bằng Observed Reality, không Mental Model

```bash
# ❌ WRONG — Viết matching logic từ giả định
# "npm sẽ preserve @_davideast/stitch-mcp@latest trong process args"

# ✅ CORRECT — Chạy ps thực tế TRƯỚC khi viết matching
$ ps aux | grep stitch
# Output: npm exec @_davideast/stitch-mcp proxy    ← @latest bị strip!
# Output: node .../stitch-mcp proxy                 ← binary path khác config

# Rồi mới viết matching logic dựa trên output thực
```

**Root Cause (Phase 14 — MCP status detection):**
- Agent viết `matchesProcess()` dựa trên mental model: "config string xuất hiện nguyên văn trong ps output".
- Thực tế: npm strip `@latest`, Docker resolve image digests, Node thay npx path bằng resolved binary.
- **Fix:** Khi implement process/service detection, LUÔN chạy command thực (`ps aux`, `lsof`, etc.) để observe actual output TRƯỚC khi viết matching logic.

---

## Changelog

| Date | Context | Lessons Added |
|------|---------|---------------|
| 2026-02-27 | Phase 14 MCP bugs: pipe deadlock, bookmark collision, npx matching | 1.1, 2.1, 3.1, 3.2 |
