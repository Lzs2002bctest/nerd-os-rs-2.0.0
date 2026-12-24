# NerdOS Rust 2.0.0 — NerdQAxe++ 固件发布

发布日期：2026-12-25

代码分支：[2.0.0-480x320](https://github.com/Lzs2002bctest/nerd-os-rs-2.0.0/tree/2.0.0-480x320)

适用硬件：NerdQAxe++（ESP32-S3，16 MB Flash，板级 `BOARD=NERDQAXEPLUS2`）



***

## 一、下载文件



| 文件                                               | 显示模式                              | 大小           | SHA-256                                                            |
| ------------------------------------------------ | --------------------------------- | ------------ | ------------------------------------------------------------------ |
| `esp-miner-factory-NerdQAxe++-2.0.0-320x170.bin` | 320×170（原厂 1.9"/2.8" 屏）           | 15,802,368 B | `06cd12bac103a2ef7d8ab1c5cf489dd55d60c9f4727dee80c7faf320929f4909` |
| `esp-miner-factory-NerdQAxe++-2.0.0-480x320.bin` | 480×320（LilyGO T-Display-S3 3.5"） | 15,802,368 B | `66caed0a2fa6ff5d220aff43ee420c2f119b45eff2610819b5eca6634bef378b` |

两个包都是**整包工厂镜像**（bootloader + 分区表 + NVS 配置 + 应用 + Web UI + OTA 数据），从 `0x0` 一次烧录即可，出厂配置已内置。

分开的组件（供自定义组合）：



| 文件                                        | 大小          | SHA-256                                                            | 烧录地址       |
| ----------------------------------------- | ----------- | ------------------------------------------------------------------ | ---------- |
| `build_320x170\esp-miner.bin`             | 3,756,448 B | `fe62979c5e80b01d51aae46b82dc2da02b8416848acdce2d99b576e4732120b1` | `0x10000`  |
| `build\esp-miner.bin`（480×320）            | 3,751,200 B | `91506a2600ce3896afbed871cbe25459e067c870a995785ab93be03862ce3ec8` | `0x10000`  |
| `build_320x170\www.bin` / `build\www.bin` | 3,145,728 B | `8c74aecd942662e74f6e435dbf1f8f89ca69d6b48514be03d5b16ccf857f5714` | `0x410000` |
| `build_320x170\config.bin`（NVS）           | 24,576 B    | `70292302703a7c69baf1d7cc637be2d1c5d279177c2f1ba99cb9f3a978a50b53` | `0x9000`   |



***

## 二、本次更新内容

### 1. 480×320 大屏支持（可选构建）



* 新增 `BIGSCREEN=1` 构建开关：编译期加 `BIGSCREEN_480x320`，只允许 `BOARD=NERDQAXEPLUS2`。

* 布局换算：水平 `sx = v*1.5`，垂直 `sy = v*32/17`；像素时钟 12.288 MHz。

* 主题图目录 `main\displays\images\themes\NerdQaxePlus2\bigscreen\`。

* 320×170 逻辑完全不变，两种模式共用一套源码、各自独立构建目录（`build\` 与 `build_320x170\`）。

### 2. 大屏红蓝通道修正



* 480×320 模式下改用 `LCD_RGB_ELEMENT_ORDER_BGR`，并 `esp_lcd_panel_mirror(panel, flip, flip)` 做水平 / 垂直镜像，解决红色与蓝色互换、画面镜像反向的问题。

### 3. 版本标识与 OTA 兼容



* 版本号写进 `esp_app_desc`：320×170 为 `2.0.0`，480×320 为 `2.0.0 480*320`（Web UI 与 OTA 页面据此显示）。

* 显示层把 `V` 固定为界面文本，`V` 后面才跟版本号；`V` 不参与版本比较，OTA 判定仍只看数字版本，升级通道不受影响。

### 4. 出厂 NVS 配置（`-Factory` 生成）



* `hostname = NerdQaxe++`

* `stratumurl = public-pool.io`，`stratumport = 3333`

* `overheat_temp = 90`（Kconfig 默认 70，允许区间 50–90 °C，出厂配置取上界 90 °C，过温关机阈值相应放宽）

* 其余网络 / 矿池字段按 `NERDQAXEPLUS2.cvs` 出厂值，首次开机后可在 Web UI 修改。

### 5. 构建脚本可移植化



* `build_320x170.ps1`：自动探测 ESP-IDF / Python 环境 /cargo/libclang，新增 `-BigScreen`、`-BuildDir`、`-Factory`、`-Config` 参数；自动清理指向旧机器路径的陈旧构建目录。

* `build_480x320.ps1`：改为薄封装，复用同一套环境，`BIGSCREEN=1` + `build\`，同样支持 `-Factory`。

* `merge_480x320.ps1`：支持 `-BuildDir` / `-Config` / `-Output`，可单独运行。

* 环境适配修复（换机器后必须的几处）：


  * 组件管理器缓存改用 `IDF_COMPONENT_CACHE_PATH`（默认 `%LOCALAPPDATA%` 下 python 无写权限，配置阶段解压 mdns 会中断）。

  * `CCACHE_DIR` / `CCACHE_TEMPDIR` 改到可写目录（默认缓存下 ccache 调用会挂住）。

  * `components\rust_core\CMakeLists.txt` 适配 Rust 1.100：`panic_immediate_abort` 不再是 build-std 特性，改为按 cargo 版本条件启用；同时兼容 ESP-IDF 6 的 `esp_libc` 命名。



***

## 三、烧录

整包（推荐，含出厂配置）：



```
esptool.py --chip esp32s3 -p COMx -b 460800 write\\\_flash 0x0 esp-miner-factory-NerdQAxe++-2.0.0-320x170.bin
```

只更新应用（保留设备现有 NVS 配置，走正常升级流程）：



```
esptool.py --chip esp32s3 -p COMx -b 460800 write\\\_flash 0x10000 build\esp-miner.bin
```

只更新 Web UI（串口方式；也可在 Web UI 的 OTA 页直接上传 `www.bin`）：



```
esptool.py --chip esp32s3 -p COMx write\\\_flash 0x410000 build\www.bin
```

三条升级通道（设备在网即可，无需串口）：



| 通道        | 接口                                | 用法                                                                                                   |
| --------- | --------------------------------- | ---------------------------------------------------------------------------------------------------- |
| 完整固件升级    | `POST /api/system/OTA`            | Web UI 的 OTA 页填固件 URL（指向 `esp-miner-factory-*.bin` 整包，15.8 MB），设备自行下载、写入 OTA 分区并重启切换；可选是否保留现有 NVS 配置 |
| Web UI 升级 | `POST /api/system/OTAWWW`         | 只替换 `www` 分区，恢复页面在无 OTP 情况下也能用                                                                       |
| GitHub 升级 | `GET/POST /api/system/OTA/github` | 查询并拉取指定 GitHub 仓库 /branch 上的版本，用于固定升级源                                                               |

> OTA 的版本比较只用数字版本号，界面上的
> `V`
> 前缀不参与比较，因此从 1.x 平滑升到 2.0.0 不会因为显示文本变化而失败。

分区布局（`partitions.csv`）：



| 名称        | 类型            | 偏移       | 大小    |
| --------- | ------------- | -------- | ----- |
| nvs       | data/nvs      | 0x9000   | 24 KB |
| phy\_init | data/phy      | 0xF000   | 4 KB  |
| factory   | app/factory   | 0x10000  | 4 MB  |
| www       | data/spiffs   | 0x410000 | 3 MB  |
| ota\_0    | app/ota\_0    | 0x710000 | 4 MB  |
| ota\_1    | app/ota\_1    | 0xB10000 | 4 MB  |
| otadata   | data/ota      | 0xF10000 | 8 KB  |
| coredump  | data/coredump | 0xF12000 | 64 KB |



***

## 四、自行构建

环境：ESP-IDF 5.3.6、esp Rust 工具链（cargo 1.100.0-nightly）、CMake 3.30.2、Ninja 1.12.1、Node 仅在重建 Web UI 时需要（`dist` 已附带，默认 `-DBUILD_WEB=OFF`）。



```
cd C:\ym\nerd-os-rs-2.0.0-main

.\build\\\_320x170.ps1                          # 320×170 应用

.\build\\\_320x170.ps1 -Factory                 # 320×170 工厂整包（含 90°C NVS 配置）

.\build\\\_480x320.ps1                          # 480×320 应用

.\build\\\_480x320.ps1 -Factory                 # 480×320 工厂整包

.\build\\\_480x320.ps1 -Factory -Config my.cvs  # 换用其它出厂配置
```

产物：`build_320x170\esp-miner.bin`、`build\esp-miner.bin`、根目录 `esp-miner-factory-*.bin`。



***

## 五、注意事项



* 两个工厂包大小相同（15,802,368 B）是正常现象：分区布局固定，尾部按最后分区结束地址对齐，差异只在应用与显示配置。

* `www.bin` 恒为 3,145,728 B，正好占满 3 MB 的 `www` 分区，属预期行为。

* `managed_components\`（mdns、lvgl 等）不入库，首次构建会按 `dependencies.lock` 取回；离线构建请提前准备缓存。

* 出厂配置里的 Wi-Fi SSID / 密码仍是模板值（`myssid` / `mypassword`），量产前请改 `NERDQAXEPLUS2.cvs` 或用 `-Config` 指定自己的 CSV。

* 从 320×170 切到 480×320（或反向）必须整包烧录，不能只换 `esp-miner.bin`：显示初始化与主题图在编译期就分别固化进固件了。



***

## 六、校验



```
Get-FileHash .\esp-miner-factory-NerdQAxe++-2.0.0-320x170.bin -Algorithm SHA256

Get-FileHash .\esp-miner-factory-NerdQAxe++-2.0.0-480x320.bin -Algorithm SHA256
```