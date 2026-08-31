# 芝加哥入室盗窃：时空风险分析与预测

[![English](https://img.shields.io/badge/Language-English-2563eb)](README.md)
[![简体中文](https://img.shields.io/badge/语言-简体中文-dc2626)](README.zh-CN.md)

[![R 流水线](https://github.com/hyzhu711-oss/STDM_Chicago_Burglary_Analysis/actions/workflows/r-pipeline.yml/badge.svg)](https://github.com/hyzhu711-oss/STDM_Chicago_Burglary_Analysis/actions/workflows/r-pipeline.yml)

这是一个端到端 R 项目：将 48,351 起带地理坐标的入室盗窃案件转化为经过前瞻验证的热点风险面，并建立社区级提前一周预测基准。项目围绕时间留出集、滚动窗口回测、空间诊断与结果复现展开，重点检验模型对未来数据的泛化能力。

## 核心结果

| 评估项目 | 结果 |
|---|---:|
| 基于 2020–2024 年数据训练的 KDE 前 1% 高风险区域 | 捕获 2025 年 5.47% 的案件；PAI = 5.46 |
| 基于 2020–2024 年数据训练的 KDE 前 5% 高风险区域 | 捕获 2025 年 17.88% 的案件；PAI = 3.58 |
| 2025 年留出集最佳 RMSE / MAE | 线性时空模型：1.861 / 1.300 |
| 相较季节朴素基线的提升 | RMSE 降低 24.0%；MAE 降低 22.7% |
| 四窗口滚动回测平均 RMSE | 线性时空模型 1.617；季节朴素基线 2.267 |
| 2025 年最佳泊松偏差 | 负二项回归：1.382 |
| 平均周案件密度的全局 Moran's I | 0.485；置换检验 p = 0.0001 |
| 最佳模型残差 Moran's I | 0.096；置换检验 p = 0.0646 |

Local Moran 分析同时展示了多重检验校正的重要性：按未经校正的置换检验 p < 0.05，有 13 个社区达到显著水平；经过 Benjamini–Hochberg FDR 校正后，没有社区保持显著。

![前瞻热点验证](outputs/maps/prospective_hotspot_validation_5pct.png)

## 研究问题

1. 历史入室盗窃热点能否在真正的未来年份中保持空间稳定性？
2. 加入相邻社区的滞后案件数量后，提前一周预测能获得多大提升？
3. 灵活的机器学习模型能否稳定超过可解释的统计模型？
4. 样本外预测残差中是否仍存在空间自相关？

## 相较常规犯罪探索性分析的改进

- 在 EPSG:26916 投影坐标系中执行 KDE，使用以米为单位的数据驱动带宽，并将网格裁剪至芝加哥市界。
- 使用 2025 年记录的 9,701 起案件对历史热点图进行前瞻验证，报告命中率与预测准确性指数（PAI）。
- 周度面板加入避免时间泄漏的时间滞后特征与 Queen 邻接社区滞后特征。
- 将各模型与上一周朴素预测和 52 周季节朴素预测进行比较。
- 四窗口滚动回测与最终的 2025 年留出集完全分离。
- Local Moran's I 使用 9,999 次条件置换，同时报告原始结果和 BH-FDR 校正结果。
- 通过残差 Moran's I 检验各预测模型是否遗留系统性空间误差。

## 分析流程

```text
芝加哥犯罪数据快照 + 社区边界
                    |
                    v
           清洗、校验与空间化
                    |
          +---------+----------+
          |                    |
          v                    v
      投影坐标 KDE        77 × 312 周度面板
    2020–2024 年拟合       时间滞后 + 邻接滞后
      2025 年验证                  |
          |                        v
     命中率 / PAI       朴素 / LM / NB / RF
                                   |
                         滚动回测 + 2025 留出集
                                   |
                           残差 Moran 空间诊断
```

## 模型基准

项目在相同的“社区—周”观测上比较五类模型：

1. 上一周朴素预测。
2. 52 周季节朴素预测。
3. 线性时空模型。
4. 适用于过度离散计数数据的负二项回归。
5. 使用置换重要性的随机森林。

![滚动窗口模型比较](outputs/figures/rolling_backtest_model_comparison.png)

线性模型在 2025 年留出集上取得最低 RMSE 和 MAE，负二项回归取得最低计数偏差。结果表明，不同损失函数对应不同的最优模型，因此模型选择应与预测目标保持一致。

## 复现项目

环境要求：

- R 4.3 或更高版本；项目开发环境为 R 4.5.1。
- `DESCRIPTION` 中列出的 R 包。

安装所需依赖：

```r
required <- c(
  "tidyverse", "lubridate", "janitor", "sf", "readr",
  "MASS", "spdep", "ranger", "ggplot2"
)
install.packages(setdiff(required, rownames(installed.packages())))
```

运行完整分析流程与完整性检查：

```r
source("main.R")
source("tests/run_checks.R")
```

GitHub Actions 会在每次推送和拉取请求时重复执行相同的分析流水线。

## 仓库结构

```text
main.R                         # 完整流程入口
src/
  01_read_and_clean_crime.R
  02_eda_time.R
  03_eda_space.R
  04_kde_hotspots.R            # 投影坐标与边界裁剪 KDE
  04a_hotspot_validation.R     # 2020–2024 -> 2025 前瞻验证
  05_build_weekly_panel.R
  05a_moran_autocorr.R         # 置换检验与 FDR 校正
  06_feature_engineering.R     # 时间与邻接社区滞后特征
  07_model_baseline.R          # 朴素和线性基线
  08_model_rf.R
  08a_model_negative_binomial.R
  09_backtest_models.R
  10_compare_models.R
  11_residual_spatial_diagnostics.R
tests/run_checks.R
docs/MODEL_CARD.md
data_raw/README.md
outputs/{figures,maps,tables}/
```

## 主要输出

- `outputs/tables/prospective_hotspot_validation.csv`
- `outputs/tables/rolling_backtest_summary.csv`
- `outputs/tables/model_comparison_metrics.csv`
- `outputs/tables/residual_moran_by_model.csv`
- `outputs/tables/local_moran_community_values.csv`
- `outputs/maps/prospective_hotspot_validation_5pct.png`
- `outputs/figures/rolling_backtest_model_comparison.png`

## 数据来源与负责任使用

数据来自芝加哥市政府的 [Crimes - 2001 to Present](https://data.cityofchicago.org/Public-Safety/Crimes-2001-to-Present/ijzp-q8t2) 数据集。数据记录的是已报告案件，且记录可能被修订，不同地区和时期的报案率也可能存在差异。

本仓库服务于研究与作品集展示，适用范围是社区级时空模式分析和预测方法比较。其输出不用于评估个人风险，也不应单独作为警务资源配置依据。更多限制与负责任使用说明见[数据来源说明](data_raw/README.md)和[模型卡](docs/MODEL_CARD.md)。
