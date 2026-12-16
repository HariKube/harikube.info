---
title: "Toward Record-Scale Data Ingestion at 200 Gbps"
layout: "simple"
description: "A direct-download enterprise whitepaper on achieving 200 Gbps data ingestion with a horizontally scaled HariKube proxy tier and central metadata snapshotter."
---

## Hit 200 Gbps Ingestion Without Breaking Kubernetes Semantics

Get the full technical study on a practical path to record-scale ingestion performance-built for enterprise operators who need line-rate throughput, measurable rigor, and API conformance.

> ⚠️ **All performance figures in this study are raw write-path performance.** They cover parsing, routing, and persisting payloads only, and do **not** include RBAC authorization, request validation, or admission control, which are out of scope for the model.

### What you’ll learn
- **Line-rate outcomes (raw write path, excl. RBAC/validation/admission):** 200 Gbps network rate and **20.0 GB/s usable payload**.
- **Write-rate profile by object size (raw writes):**
  - **3 KB:** 6,666,667 writes/sec
  - **512 KB:** 39,063 writes/sec
  - **16 MB:** 1,250 writes/sec
- **Reference architecture:** **3-6 HariKube proxies** + **1 central metadata snapshotter (M)** as the sole revision-map writer.
- **Scale-out data plane:** **36 TiDB targets**, **36 NVMe drives**, and **384 bbolt shards**.
- **Commodity footprint:** designed around **7-10 commodity hosts**.
- **etcd-equivalent impact framing:** 500k-record clusters replaced every **27.78s (low end)** to **10.42s (high end)**.
- **Fleet-level implication:** up to **17,280 replacements/hour** for 10k clusters.
- **Evidence discipline:** explicit **[MEASURED] / [ASSUMED] / [DERIVED]** tags, Assumption Register, Claim Strength Matrix, and a five-gate empirical validation plan.
- **Honest scope:** every throughput figure is raw write performance - RBAC authorization, validation, and admission control are explicitly excluded from the model and add overhead in production.
- **Platform safety:** Kubernetes API conformance is preserved.

<img alt="Toward Record-Scale Data Ingestion at 200 Gbps" src="/images/toward_record-scale_data_ingestion_at_200_gbps_enterprise_edition.jpeg" />

[Download the full whitepaper (PDF)](/whitepapers/toward_record-scale_data_ingestion_at_200_gbps_enterprise_edition.pdf)

<h2>Preview</h2>
<iframe src="/whitepapers/toward_record-scale_data_ingestion_at_200_gbps_enterprise_edition.pdf" style="width: 100%; height:768px;"></iframe>
