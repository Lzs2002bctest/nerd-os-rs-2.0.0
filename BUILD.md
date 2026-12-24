# NerdOS (Rust) — Windows 原生构建说明

本文件记录在**本机 Windows 环境**上已验证通过的构建路径。上游 `readme.md` 的
Building 章节走 Docker（`shufps/esp-idf-builder-rs:5.3.6`），本机没有 Docker，
改用仓库自带的 PowerShell 脚本 `build_320x170.ps1` / `build_480x320.ps1`，
它们调用本地 ESP-IDF + esp Rust 工具链，产物与 Docker 路线一致。

首次实测：2026-12-25，BOARD=NERDQAXEPLUS2，两套屏幕布局均构建通过。

---

## 1. 速查

```powershell
# 320x170 标准屏（产物在 build_320x170\）
.\build_320x170.ps1
.\build_320x170.ps1 -Factory                        # + NVS 配置 + 合并 factory 镜像
.\build_320x170.ps1 -Factory -Config my.cvs         # 用自己的配置

# 480x320（LilyGO T-Display-S3 3.5"，产物在 build\）
.\build_480x320.ps1
.\build_480x320.ps1 -Factory -Config my.cvs

# 只合并（已有构建目录）
.\merge_480x320.ps1 -BuildDir build_320x170 -Output out.bin [-Config build_320x170\config.bin]

# 烧写
idf.py -p COMx flash monitor
python -m esptool --chip esp32s3 -p COMx -b 460800 write_flash 0x0 <factory.bin>
```

两套布局用不同构建目录（`build_320x170` / `build`），可以共存，切换不需要
fullclean。

---

## 2. 工具链清单（本机实际版本）

| 组件 | 版本 | 路径 |
| --- | --- | --- |
| ESP-IDF | 5.3.6 | `C:\m\idf-extract\esp-idf-v5.3.6`（`IDF_PATH`） |
| IDF Python 环境 | idf5.3_py3.11 | `C:\m\esp-tools-5.3\python_env\idf5.3_py3.11_env` |
| Xtensa GCC | esp-13.2.0_20250707 | IDF tools 内 |
| CMake / Ninja | 3.30.2 / 1.12.1 | IDF tools 内 |
| Rust | 1.100.0-nightly (esp) | `C:\m\esp-rust\esp`（无 rustup；`CARGO_HOME=C:\m\.cargo`） |
| rust-src | 已安装 | 供 `-Zbuild-std` 使用 |
| libclang | esp-21.1.3_20260408 | `LIBCLANG_PATH` 已指向，bindgen 用 |
| ccache | 4.12.1 | `C:\m\ccache` |
| esptool | 4.14.0 | IDF Python 环境内 |
| Node / npm | 22.23.2 / 10.9.8 | 仅 Web UI 构建需要 |
| Docker | 未安装 | 本流程不需要 |

Rust 目标：`xtensa-esp32s3-espidf`，通过 `-Zbuild-std=std,panic_abort` 现编
std；`rust_core` 编译为 `librust_core.a` 后被 CMake 当静态库链接进固件。

---

## 3. 一次性准备：Web UI

`main\http_server\axe-os\dist` **不被 git 跟踪**，全新检出是空的，脚本会在
`exit 2` 处停下（错误信息 `Web UI dist not found`）。先生成一次：

```powershell
cd C:\ym\nerd-os-rs-2.0.0\main\http_server\axe-os
npm ci
npm run build
```

产物 `dist\axe-os` 只保留 `.gz`，总计约 2.27 MB，小于 3 MB 的 www 分区。
只有 PostCSS/Angular 代码变动时才需要重跑。

脚本以 `-DBUILD_WEB=OFF` 配置 CMake，即固件构建直接用这份预构建的 dist，
不需要在 IDF 构建里调 npm。

---

## 4. 构建 320x170（标准屏）

```powershell
cd C:\ym\nerd-os-rs-2.0.0
.\build_320x170.ps1
```

产物：`build_320x170\esp-miner.bin`、`build_320x170\www.bin`。

## 5. 构建 480x320（T-Display-S3 3.5"）

```powershell
.\build_480x320.ps1
```

设置 `BIGSCREEN=1`，产物在 `build\`。`BIGSCREEN=1` 仅允许
`BOARD=NERDQAXEPLUS2`，否则 CMake 直接报错。

---

## 6. Factory 镜像（把 NVS 配置烧进 0x9000）

配置模板：`NERDQAXEPLUS2.cvs`（仓库根目录）。**默认值是示例**：WiFi 为
`myssid` / `mypassword`，矿池 `public-pool.io:3333`，钱包是模板地址。真机使用前
必须改这几行：

```
hostname,wifissid,wifipass,stratumurl,stratumport,stratumuser,stratumpass,stratumdiff
```

生成：

```powershell
.\build_320x170.ps1 -Factory -Config my.cvs      # 产物 esp-miner-factory-NerdQAxe++-2.0.0-320x170.bin
.\build_480x320.ps1 -Factory -Config my.cvs      # 产物 ...-480x320.bin
```

内部步骤：

1. `nvs_partition_gen.py generate <cvs> <build>\config.bin 0x6000`
   （nvs 分区 = 0x9000 起、24 KB）
2. `esptool merge_bin --chip esp32s3 --flash_mode dio --flash_size 16MB --flash_freq 80m`
   依次拼接：`0x0` bootloader、`0x8000` 分区表、`0x9000` config.bin、
   `0x10000` app、`0x410000` www、`0xf10000` ota_data_initial
3. 输出 15.8 MB（0xF12000）整片镜像，烧写偏移 `0x0`

不加 `-Factory` 时 `merge_480x320.ps1` 只合并固件与 Web UI，不带 NVS，设备
上电后走配置 AP（captive portal）自行设置 WiFi / 矿池。

---

## 7. 烧写与调试

```powershell
# 全量烧写（bootloader/分区表/app/www/ota）+ 串口日志
idf.py -p COMx flash monitor

# 整片 factory 镜像
python -m esptool --chip esp32s3 -p COMx -b 460800 write_flash 0x0 <factory.bin>
```

设备需进下载模式：按住 `boot` 再复位。串口驱动未装时设备管理器里不会出现
COM 口，`idf.py flash` 也就不可能成功。

截图调试（本机已验证可用，走 CMake 选项而非环境变量）：

```powershell
idf.py -B build_320x170 -DRUST_CORE_SCREENSHOT=ON reconfigure
.\build_320x170.ps1     # 复用同一构建目录，CMake 缓存里保留该选项
```

core dump 诊断构建（上游用 `SDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.coredump"`，
本机尚未实测）：设置该环境变量后需要先在干净构建目录里 `set-target esp32s3`
再 build，否则旧 sdkconfig 会盖住新默认值。

---

## 8. 产物与分区占用（实测）

| 产物 | 大小 | 说明 |
| --- | --- | --- |
| `build_320x170\esp-miner.bin` | 3,756,448 B (0x3951a0) | app 分区 4 MB，余 10% |
| `build\esp-miner.bin` | 3,751,216 B (0x393d30) | app 分区 4 MB，余 11% |
| `www.bin` | 3,145,728 B | SPIFFS 按 3 MB 分区整段生成，恒为该尺寸 |
| `config.bin` | 24,576 B | nvs 分区 0x6000 写满 |
| factory 合并镜像 | 15,802,368 B | 0xF12000，即 16 MB flash 全量映射 |

分区表（`partitions.csv`）：nvs `0x9000/24K`、phy `0xf000/4K`、
factory app `0x10000/4M`、www `0x410000/3M`、ota_0 `0x710000/4M`、
ota_1 `0xb10000/4M`、otadata `0xf10000/8K`、coredump `64K`。

构建时间：干净目录全量约 5 分钟（首次需联网拉 lvgl 8.3.11 / espressif mdns
1.16.1 与 crates），ccache 与 cargo 缓存命中后明显更快。

---

## 9. 常见问题

**`Web UI dist not found`**
未生成 `main\http_server\axe-os\dist`，按第 3 节先 `npm ci && npm run build`。

**`CMakeCache.txt` 里是别的路径 / 构建目录被删掉**
脚本会读 `CMAKE_HOME_DIRECTORY`，与当前路径不符就把整个构建目录删掉重来。
构建目录不能跨机器复制。

**换板型或切布局后报错**
`BOARD` 变了必须 `idf.py fullclean` + `set-target esp32s3`。切 320x170/480x320
只要用各自的构建目录即可（`-DBUILD_WEB=OFF` 与 `DISPLAY_BIGSCREEN` 存在
CMake 缓存里）。

**`WinError 5` / 组件缓存无写权限**
脚本把 `IDF_COMPONENT_CACHE_PATH` 指向 `C:\m\esp-tools-5.3\cm-cache`，
默认的 `%LOCALAPPDATA%\Espressif\...\Cache` 在本机不可写。

**ccache 卡住不编译**
脚本把 `CCACHE_DIR` / `CCACHE_TEMPDIR` 指向 `C:\m\ccache`；默认
`%LOCALAPPDATA%\ccache` 在子进程里不可用。

**bindgen 找不到 libclang**
需要 `LIBCLANG_PATH` 指向 esp-clang 的 `bin`（本机
`C:\Espressif\tools\esp-clang-libs\esp-21.1.3_20260408\esp-clang\bin`）。

**没有 rustup**
本机是 espup 风格的无 rustup 安装，靠 `RUSTUP_TOOLCHAIN=esp` 与
`CARGO_HOME` 生效；`cargo` 位于 `C:\m\esp-rust\esp\bin`。

**CA bundle 校验报错**
`CMakeLists.txt` 要求 sdkconfig 里 `CONFIG_MBEDTLS_CUSTOM_CERTIFICATE_BUNDLE_PATH`
等于 `certificates/cacert-2026-10-20.pem`，改 sdkconfig 时不要动这几项。

---

## 10. 提交前自检（Rust 代码）

上游的做法（Docker）：

```powershell
docker run --rm -v "$PWD":/home/builder/project -w /home/builder/project/components/rust_core `
    shufps/esp-idf-builder-rs:5.3.6 `
    bash -c 'cargo fmt --all --check && cargo clippy --all-targets -- -D warnings && cargo test --release'
```

本机没有 Docker，可在 `components\rust_core` 下用本地工具链执行同样三条
命令（host 测试会编译 libsecp256k1 与 ESP-IDF 桩函数）。

---

## 11. 复现性验证（2026-12-25 实测）

同一份源码做了两次相互独立的构建，第二次用全新构建目录
（`-BuildDir build_verify`），不共享任何 CMake 缓存：

| 构建 | 目录 | 耗时 | 结果 |
| --- | --- | --- | --- |
| 320x170 | `build_320x170` | 5.2 min（首次，需下载组件与 crates） | 通过 |
| 320x170 | `build_verify` | 4.5 min（ccache 已热） | 通过 |
| 480x320 | `build` | 4.4 min | 通过 |

产物比对：

- `www.bin`、`config.bin`：SHA-256 **完全一致**
- `esp-miner.bin`：大小一致（3,751,216 B），仅 66 字节不同，位置在
  `esp_app_desc_t` 内嵌的编译时间（`03:02:05` vs `03:22:08`，日期同为
  `Dec 25 2026`），以及由它派生的 ELF SHA-256 和尾部镜像校验和

结论：除嵌入的构建时间戳外可复现。这是 ESP-IDF app descriptor 的既有行为，
不是环境差异；要做到逐字节一致，需要让 app descriptor 也使用
`SOURCE_DATE_EPOCH`（当前 `CMakeLists.txt` 的 `set(ENV{SOURCE_DATE_EPOCH} 0)`
没有覆盖这两个字段）。

构建日志留在 `build_logs/`：`build_check.log`、`build_check_480x320.log`、
`build_check_320x170_factory.log`。
