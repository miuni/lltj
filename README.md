# lltj — VPS 流量统计 / VPS Traffic Statistics

一个轻量的 VPS 流量统计一键脚本。安装后输入 **`ll`** 即可打开菜单，查看统计周期内用量、总流量配额、剩余流量和累计用量。

A lightweight one-click VPS traffic statistics script. After installation, type **`ll`** to open the menu and see period usage, quota, remaining traffic, and cumulative usage.

## 功能 / Features

- 输入 `ll` 调出菜单，默认页面直接显示：
  - 设置时间段（起始 ~ 结束日期）内的下行 / 上行 / 计费流量
  - VPS 总流量、已用百分比进度条、剩余流量
  - 日均流量与预计周期结束用量
  - 今日流量与累计流量（自开始统计之日起）
- 设置中可调整：
  - 语言：中文 / English
  - 统计起始日期、结束日期
  - VPS 总流量（如 `1000`、`500GB`、`1TB`，`0` = 不限量）
  - 流量计算方式：仅下行 / 仅上行 / 上下行
  - 统计网卡（默认自动识别默认路由网卡）
- 周期内每日明细、清空数据、菜单内一键更新脚本、卸载
- 每分钟自动采样网卡计数器（systemd timer，退回 cron），重启后计数器清零也能正确衔接
- 无第三方依赖，仅需 bash + coreutils/awk（Linux）

- Type `ll` for the menu. The default page shows period download/upload/counted traffic, quota with a progress bar and remaining traffic, daily average and projection, plus today's and cumulative usage.
- Settings: language (中文/English), start/end dates, total quota, counting mode (download / upload / both), and interface. One-click self-update from the menu.
- Samples interface counters every minute (systemd timer, cron fallback); counter resets after reboot are handled.
- No third-party dependencies: bash + coreutils/awk on Linux.

## 安装 / Installation

### 方式一：克隆仓库（私人仓库推荐）/ Clone (recommended for private repos)

```bash
git clone https://github.com/miuni/lltj.git
cd lltj
bash install.sh
```

### 方式二：一键命令 / One-liner

私人仓库需要带 GitHub Token（需要对该仓库有读权限的 fine-grained token）：

```bash
export GITHUB_TOKEN=<your-token>
curl -fsSL -H "Authorization: Bearer $GITHUB_TOKEN" \
  -H "Accept: application/vnd.github.raw" \
  https://api.github.com/repos/miuni/lltj/contents/install.sh | bash
```

若仓库为公开仓库，可直接：

```bash
curl -fsSL https://raw.githubusercontent.com/miuni/lltj/main/install.sh | bash
```

安装脚本会：把 `ll` 装到 `/usr/local/bin/ll`（非 root 用户为 `~/.local/bin/ll`）、创建配置/数据目录、启用每分钟采样的 systemd timer（无 systemd 时用 cron），并立即做一次基线采样。在交互终端中安装完成后会自动打开菜单。

## 使用 / Usage

```bash
ll              # 打开菜单 / open menu
ll --status     # 只打印状态（适合脚本调用）/ print status once
ll --collect    # 采样一次（定时任务使用）/ sample counters once
ll --update     # 从 GitHub 更新脚本 / update script from GitHub
ll --help       # 帮助 / help
```

菜单示例 / Menu example:

```
════════════════════════════════════════════
  VPS 流量统计 (lltj)    网卡: eth0
════════════════════════════════════════════
统计周期: 2026-12-01 ~ 2026-12-31   (剩余天数: 12)
周期下行: 123.45 GB    周期上行: 98.76 GB
周期计费流量 (上下行): 222.21 GB
总流量: 1000.00 GB    已用: 22.2%    剩余: 777.79 GB
[████░░░░░░░░░░░░░░░░] 22.2%
日均流量: 11.70 GB    预计周期结束用量: 362.70 GB
────────────────────────────────────────────
今日: ↓ 3.21 GB    ↑ 2.87 GB
累计下行: 456.78 GB    累计上行: 390.12 GB
累计计费流量 (上下行): 846.90 GB  (累计自开始统计之日起)

  1) 刷新
  2) 设置
  3) 周期内每日明细
  4) 清空统计数据
  5) 更新脚本
  6) 卸载
  0) 退出
请选择:
```

首次使用建议进「设置」确认：统计周期（默认当月 1 日 ~ 月末）、总流量、计算方式（按服务商计费规则选下行/上行/上下行）。

## 更新 / Updating

菜单中选「5) 更新脚本」（或运行 `ll --update`）：脚本会从 GitHub 仓库拉取最新版 `ll`，校验通过后替换并自动重启菜单，配置和统计数据保留，旧版备份为 `ll.bak`。

私人仓库下载需要 Token，先设置再运行：

```bash
export GITHUB_TOKEN=<your-token>
ll --update
```

也可以用 git 更新：`cd lltj && git pull && bash install.sh`。

Choose "5) Update script" in the menu (or run `ll --update`). It downloads the latest `ll` from GitHub, validates it, replaces the installed copy (old version kept as `ll.bak`), and restarts the menu. Config and data are preserved. Private repos need `GITHUB_TOKEN` set, as above.

## 工作原理与说明 / How it works & notes

- 每分钟读取主网卡 `/sys/class/net/<iface>/statistics/{rx,tx}_bytes`，与上次采样的差值累加到当天记录。数据保存在 `/var/lib/lltj/daily.tsv`（非 root：`~/.local/share/lltj/`），配置在 `/etc/lltj/config`（非 root：`~/.config/lltj/`）。
- **统计从安装时刻开始**：安装前的流量无法追溯，累计值为自开始统计之日起的总量。
- VPS 重启后网卡计数器清零，脚本会识别计数器回退并正确衔接，不会产生负数或重复计数。
- 容量换算为 1024 进制（1 GB = 1024 MB）。部分服务商按 1000 进制计费，配额设置时可预留余量。
- 跨午夜的差值归入采样当天；每分钟采样一次，误差可忽略。
- 卸载：菜单中选「卸载」，或手动删除 `/usr/local/bin/ll`、systemd timer（`lltj-collect.timer`）与数据目录。

- Counters are sampled every minute; deltas are accumulated per day in `/var/lib/lltj/daily.tsv`, config in `/etc/lltj/config` (XDG paths for non-root).
- **Statistics start at installation time**; earlier traffic cannot be recovered.
- Counter resets after reboot are detected and handled.
- Sizes are 1024-based. Some providers bill 1000-based; leave headroom in the quota if so.

## 常见问题 / FAQ

**输入 `ll` 提示 command not found？**
确认 `/usr/local/bin`（或 `~/.local/bin`）在 `PATH` 中，或重新登录 SSH。也可以直接运行 `/usr/local/bin/ll`。

**流量和服务商面板对不上？**
先确认「流量计算方式」与服务商计费规则一致（有的只算出站/上行，有的上下行都算），再确认统计周期与服务商的账单周期一致。另外本脚本从安装时开始统计，安装前的用量不在内。

**换了网卡 / 多网卡？**
在「设置 → 统计网卡」中手动指定，切换后会重新建立基线，不会误计历史差值。

## License

MIT
