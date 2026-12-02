# 外壳脚本（Fusion 360）

外壳都是用 Fusion API 脚本建模的，这里是**当前版本**（底座 v17、麦头外壳 v5）的脚本（底座 2026-11-29，麦头 2026-11-06）。更早的版本（底座 v1–v16、麦头 v1–v4）和还没定稿的麦头 v6–v9 不在仓库里。

- 路径都放在脚本开头：
  - `REPO`：本仓库在哪里，默认是 `~\Desktop\游戏麦克风`。放在别处时只要改这一个；
  - `FOLDER`：参考模型所在的文件夹（`参考模型/`、`麦头_v5/`）；
  - `MODELS`：厂家 STEP 模型所在的文件夹（`电路板/厂家3D模型/`）；
  - `RAW`：中间网格放在系统临时文件夹的 `rawbase17/` 里；
  - `OUT`：导出到哪里。
- **顶面文字**：`base_v17.py` 默认顶面不带字（`TOP_LABEL = None`）。想在顶面写字（比如名字）：在 `labels_v14.py` 的 `TOP` 里写上文字和字高，运行它，把 `labels_v14.txt` 里新生成的那一项贴进 `base_v17.py` 的 `GLYPHS`，再把 `TOP_LABEL` 设成这一项的名字。字会和其他标识一样做成第二色嵌件，位置在鹅颈孔和前沿之间。
- 设计说明见 `设计参考.md`：§32 是底座，§33 是麦头外壳，§35 是麦头座对指向性的影响。

## 怎么在 Fusion 里运行

Fusion 要开着，并且启用它自带的 MCP 服务器（本机 `127.0.0.1:27190`）。然后：

```bash
python fmcp.py script 底座_v17/base_v17.py
```

脚本必须定义 `run(_context)`。它会在一个新的、未保存的文档里把模型建出来。`fmcp.py` 还能列工具（`list`）和截视口图（`shot`）。

## 文件

| 文件 | 作用 |
|---|---|
| `fmcp.py` | Fusion 本地 MCP 服务器的小客户端，用来跑脚本、截图 |
| `底座_v17/base_v17.py` | 底座 v17 的完整建模脚本：托盘（地板里 8 颗 M10 螺母做配重）、上盖（鹅颈螺母口袋、后面两根 M3 热熔螺母柱、前面两根 M2 自攻螺柱）、文字和图标的嵌件；同时导入主板和灯板查干涉，并把上盖沿装配路径扫一遍。灯窗高度只改 `LED_DROP` 一个数。带装配扫描，跑一遍约 4 分钟 |
| `底座_v17/labels_v14.py` | （v14 以后文字没再改）生成文字和图标的多边形，写到 `labels_v14.txt`：侧面文字用 Bahnschrift，可选的顶面文字用 Segoe Print 粗体，字高 6 mm。需要 numpy、Pillow 和这两个 Windows 字体 |
| `底座_v17/front_icons.py` | 正面状态灯图标的轮廓（拾音、静音、降噪），`labels_v14.py` 会调用它 |
| `底座_v17/labels_v14.txt` | 上面两个脚本的输出。这份数据已经贴进 `base_v17.py` 里了，只有改文字时才要重跑 |
| `底座_v17/涂色/` | 把底座做成**一个**双色 3MF 的流程，见下一节 |
| `底座_v17/打印文件/` | 生成带切片设置的上盖 3MF 和前脸试片，见下一节末尾 |
| `麦头_v5/head_v5.py` | 麦头外壳 v5：上下两半夹住麦头板，前端面在 x = 29 mm，后面接 M8 螺母和鹅颈 |
| `麦头_v5/export_head_v5.py` | 导出麦头的两半 STL 和含电路板的 STEP |
| `麦头_v5/micboard_head.step` | 麦头板模型：原点在板尖、板子中线上，`head_v5.py` 会导入它 |
| `参考模型/mainboard_full.step`、`ledboard_full.step` | 2026-10-29 从 KiCad 导出的主板、灯板（含全部元件），`base_v17.py` 用来定位和查干涉。和根目录的 `主板PCB.step`、`灯板PCB.step` 不是同一次导出 |

`base_v17.py` 还会从 `电路板/厂家3D模型/` 导入 USB-C 座（`TYPE-C-31-M-12--3DModel-STEP-56544.STEP`）和电位器（`RK09K1110-K25-C1-B103.stp`）的厂家模型。

## 底座双色 3MF 的流程

两种颜色放在**同一个**网格里：嵌件那部分三角形标成涂色（`paint_color="8"`），不拆成外壳和嵌件两个零件。Bambu Studio 打开以后直接就是两色。

1. 在 Fusion 里运行 `base_v17.py`，建出底座。
2. 在同一个文档里运行 `涂色/export_base.py`：
   - 把托盘、上盖、两个嵌件和两块板导出成高精度 STL，放到 `RAW`；
   - 把主板和装配体的 STEP 导出到 `外壳/底座_v17_导出/`。
3. `python 涂色/stitch1.py <RAW>`：把嵌件缝进外壳，生成 `stage1.pkl` 和 `jobs.json`。`stitch.py` 是它读进来用的函数库，不单独运行。
4. 在 MATLAB 里运行 `涂色/cdt_run.m`（读写同一个 `RAW`）：对缝合处的侧壁做约束 Delaunay 三角剖分，生成 `cdt.json`。
5. `python 涂色/stitch2.py <RAW> <OUT>`：合成 `底座_v17_双色.3mf`。`<OUT>` 是文件夹，要先建好。
6. 带设置的打印文件（可选，设置从一个已经在 Bambu Studio 里存过的 3MF 里取）：
   - `python 打印文件/pack_cover.py <带设置的 3MF> <双色 3MF> <输出>`：只留上盖，加上切片设置。
   - 在 Fusion 里运行 `打印文件/teststrip.py`，切出前脸试片的 STL 放到 `RAW`；再运行 `python 打印文件/pack_strip.py <带设置的 3MF> <RAW>/teststrip.stl <输出>`。试片用来在打整件上盖之前确认灯窗高度。

## 麦头外壳

1. 运行 `麦头_v5/head_v5.py`。
2. 再运行 `麦头_v5/export_head_v5.py`，导出上半、下半的 STL 和含电路板的 STEP。

仓库里 `外壳/麦头_v5_导出/` 下的打印排版 3MF 是之后在 Bambu Studio 里排好的。
