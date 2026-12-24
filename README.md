# lltj — VPS 流量统计 / VPS Traffic Statistics

**[中文](#中文) | [English](#english)**

---

## 中文

一个轻量的 VPS 流量统计一键脚本。安装后输入 **`lltj`** 即可打开菜单，查看统计周期内用量、总流量配额、剩余流量和累计用量。（命令不用 `ll`，因为很多系统自带 `ll` = `ls -la` 别名，会把脚本盖住。）

### 功能

- 输入 `lltj` 调出菜单，默认页面直接显示：
  - 设置时间段（起始 ~ 结束日期）内的下行 / 上行 / 计费流量
  - VPS 总流量、已用百分比进度条、剩余流量
  - 日均流量与预计周期结束用量
  - 今日流量与累计流量（自开始统计之日起）
- 设置中可调整：
  - 语言：中文 / English
  - 统计周期：简单设置（只填每月起始日，如每月 15 日，周期自动滚动）或自定义设置（手动填起始/结束日期）
  - VPS 总流量（如 `1000`、`500GB`、`1TB`，`0` = 不限量）
  - 流量计算方式：仅下行 / 仅上行 / 上下行
  - 统计网卡（默认自动识别默认路由网卡）
- 周期内每日明细、清空数据、菜单内一键更新脚本、卸载
- 每分钟自动采样网卡计数器（systemd timer，无 systemd 时退回 cron），重启后计数器清零也能正确衔接
- 无第三方依赖，仅需 bash + coreutils/awk（Linux）

### 安装

方式一：一键命令（推荐）

```bash
curl -fsSL https://raw.githubusercontent.com/xiaoxiami556/lltj/main/install.sh | bash
```

方式二：克隆仓库

```bash
git clone https://github.com/xiaoxiami556/lltj.git
cd lltj
bash install.sh
```

安装脚本会：把 `lltj` 装到 `/usr/local/bin/lltj`（非 root 用户为 `~/.local/bin/lltj`）、创建配置/数据目录、启用每分钟采样的 systemd timer（无 systemd 时用 cron），并立即做一次基线采样。在交互终端中安装完成后会自动打开菜单。

### 使用

```bash
lltj              # 打开菜单
lltj --status     # 只打印状态（适合脚本调用）
lltj --collect    # 采样一次（定时任务使用）
lltj --update     # 从 GitHub 更新脚本
lltj --help       # 帮助
```

菜单示例：

```
════════════════════════════════════════════════
  VPS 流量统计 (lltj)  v1.4.1          网卡: eth0
════════════════════════════════════════════════

▸ 统计周期  2026-12-15 ~ 2027-01-14
  简单 · 每月起始日 15 · 剩余天数 26
    下行           126.61 GB
    上行           101.64 GB
    计费流量       228.25 GB (上下行)

▸ 配额
    总流量        1000.00 GB
    已用               22.8% [█████░░░░░░░░░░░░░░░]
    剩余           771.75 GB
    日均流量        45.65 GB
    预计用量         1.38 TB

▸ 今日  ↓ 3.21 GB    ↑ 2.87 GB

▸ 累计  ↓ 126.61 GB    ↑ 101.64 GB    计费流量 228.25 GB
  (累计自开始统计之日起)

────────────────────────────────────────────────
  1) 刷新
  2) 设置
  3) 周期内每日明细
  4) 清空统计数据
  5) 更新脚本
  6) 卸载
  0) 退出
请选择:
```

首次使用建议进「设置」确认：统计周期（默认简单设置、每月 1 日起；服务商若按开通日重置，在「设置 → 统计周期设置 → 简单设置」填每月起始日即可）、总流量、计算方式（按服务商计费规则选下行/上行/上下行）。

### 更新

菜单中选「5) 更新脚本」（或运行 `lltj --update`）：脚本会从 GitHub 仓库拉取最新版 `lltj`，校验通过后替换并自动重启菜单，配置和统计数据保留，旧版备份为 `lltj.bak`。

也可以用 git 更新：`cd lltj && git pull && bash install.sh`。（若使用私人 fork，更新前需先 `export GITHUB_TOKEN=<your-token>`。）

### 工作原理与说明

- 每分钟读取主网卡 `/sys/class/net/<iface>/statistics/{rx,tx}_bytes`，与上次采样的差值累加到当天记录。数据保存在 `/var/lib/lltj/daily.tsv`（非 root：`~/.local/share/lltj/`），配置在 `/etc/lltj/config`（非 root：`~/.config/lltj/`）。
- **统计从安装时刻开始**：安装前的流量无法追溯，累计值为自开始统计之日起的总量。
- VPS 重启后网卡计数器清零，脚本会识别计数器回退并正确衔接，不会产生负数或重复计数。
- 容量换算为 1024 进制（1 GB = 1024 MB）。部分服务商按 1000 进制计费，配额设置时可预留余量。
- 跨午夜的差值归入采样当天；每分钟采样一次，误差可忽略。
- 卸载：菜单中选「卸载」，或手动删除 `/usr/local/bin/lltj`、systemd timer（`lltj-collect.timer`）与数据目录。

### 常见问题

**输入 `lltj` 提示 command not found？**
确认 `/usr/local/bin`（或 `~/.local/bin`）在 `PATH` 中，或重新登录 SSH。也可以直接运行 `/usr/local/bin/lltj`。

**流量和服务商面板对不上？**
先确认「流量计算方式」与服务商计费规则一致（有的只算出站/上行，有的上下行都算），再确认统计周期与服务商的账单周期一致。另外本脚本从安装时开始统计，安装前的用量不在内。

**换了网卡 / 多网卡？**
在「设置 → 统计网卡」中手动指定，切换后会重新建立基线，不会误计历史差值。

### 许可证

MIT

---

## English

A lightweight one-click VPS traffic statistics script. After installation, type **`lltj`** to open the menu and see period usage, total quota, remaining traffic, and cumulative usage. (The command is not `ll` because many systems alias `ll` to `ls -la`, which would shadow the script.)

### Features

- Type `lltj` to open the menu. The default page shows:
  - Download / upload / counted traffic within the configured period (start ~ end date)
  - Total VPS quota, used-percentage progress bar, and remaining traffic
  - Daily average and projected usage at period end
  - Today's traffic and cumulative traffic (since statistics started)
- Adjustable in Settings:
  - Language: 中文 / English
  - Statistics period: simple mode (just set the monthly start day, e.g. the 15th, and the cycle rolls automatically) or custom mode (set start/end dates manually)
  - Total VPS quota (e.g. `1000`, `500GB`, `1TB`; `0` = unlimited)
  - Counting mode: download only / upload only / download + upload
  - Interface to monitor (defaults to the default-route interface)
- Daily details within the period, data reset, one-click self-update from the menu, and uninstall
- Samples interface counters every minute (systemd timer, cron fallback); counter resets after reboot are handled correctly
- No third-party dependencies: bash + coreutils/awk on Linux

### Installation

Option 1: one-liner (recommended)

```bash
curl -fsSL https://raw.githubusercontent.com/xiaoxiami556/lltj/main/install.sh | bash
```

Option 2: clone the repository

```bash
git clone https://github.com/xiaoxiami556/lltj.git
cd lltj
bash install.sh
```

The installer places `lltj` at `/usr/local/bin/lltj` (`~/.local/bin/lltj` for non-root users), creates the config/data directories, enables a per-minute systemd timer (cron if systemd is unavailable), and takes an initial baseline sample. In an interactive terminal the menu opens automatically after installation.

### Usage

```bash
lltj              # open the menu
lltj --status     # print status once (for scripts)
lltj --collect    # sample counters once (used by the timer/cron)
lltj --update     # update the script from GitHub
lltj --help       # show help
```

Menu example:

```
════════════════════════════════════════════════
  VPS Traffic Statistics (lltj)  v1.4.1          Interface: eth0
════════════════════════════════════════════════

▸ Period  2026-12-15 ~ 2027-01-14
  simple · Monthly start day 15 · days left 26
    Download       126.61 GB
    Upload         101.64 GB
    Counted        228.25 GB (download + upload)

▸ Quota
    Total quota   1000.00 GB
    Used               22.8% [█████░░░░░░░░░░░░░░░]
    Remaining      771.75 GB
    Daily avg       45.65 GB
    Projected        1.38 TB

▸ Today  ↓ 3.21 GB    ↑ 2.87 GB

▸ Cumulative  ↓ 126.61 GB    ↑ 101.64 GB    Counted 228.25 GB
  (cumulative since statistics started)

────────────────────────────────────────────────
  1) Refresh
  2) Settings
  3) Daily details in period
  4) Reset statistics data
  5) Update script
  6) Uninstall
  0) Exit
Choose:
```

On first use, open Settings and confirm: the statistics period (simple mode starting on the 1st by default; if your provider resets on your signup day, set that monthly start day under Settings → Statistics period → Simple), the total quota, and the counting mode (match your provider's billing rule: download, upload, or both).

### Updating

Choose "5) Update script" in the menu (or run `lltj --update`): the script downloads the latest `lltj` from GitHub, validates it, replaces the installed copy, and restarts the menu. Config and statistics data are preserved, and the old version is kept as `lltj.bak`.

You can also update with git: `cd lltj && git pull && bash install.sh`. (With a private fork, run `export GITHUB_TOKEN=<your-token>` first.)

### How it works & notes

- Every minute it reads the main interface counters at `/sys/class/net/<iface>/statistics/{rx,tx}_bytes`; the delta since the previous sample is added to that day's record. Data lives in `/var/lib/lltj/daily.tsv` (non-root: `~/.local/share/lltj/`), config in `/etc/lltj/config` (non-root: `~/.config/lltj/`).
- **Statistics start at installation time**: earlier traffic cannot be recovered, so cumulative figures count from when statistics started.
- Interface counters reset to zero on reboot; the script detects the rollback and continues correctly, with no negative or double counting.
- Sizes are 1024-based (1 GB = 1024 MB). Some providers bill 1000-based; leave some headroom in the quota if so.
- A delta spanning midnight is attributed to the sampling day; with per-minute sampling the error is negligible.
- Uninstall: choose "Uninstall" in the menu, or manually remove `/usr/local/bin/lltj`, the systemd timer (`lltj-collect.timer`), and the data directory.

### FAQ

**`lltj` says "command not found"?**
Make sure `/usr/local/bin` (or `~/.local/bin`) is in your `PATH`, or log in again over SSH. You can also run `/usr/local/bin/lltj` directly.

**Numbers don't match the provider's panel?**
First check that the counting mode matches the provider's billing rule (some count outbound/upload only, others count both), and that the statistics period matches the billing cycle. Also note this script only counts from installation time; earlier usage is not included.

**Changed interface / multiple interfaces?**
Pick the interface manually under Settings → Interface. Switching re-establishes the baseline, so no historical delta is miscounted.

### License

MIT
