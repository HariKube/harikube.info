---
title: "A New Cluster Every 27 Seconds: Why We Rebuilt the Write Path for 200 Gbps"
date: 2026-12-11
author: "Richard Kovacs"
description: "Our new sensitivity study models a horizontally scaled HariKube proxy tier with a central metadata snapshotter at 200 Gbps - and quantifies exactly why etcd-based strategies collapse long before they get there."
categories: ["Technical Leaders", "Platform Engineers"]
tags: ["software-architecture", "platform-engineering", "kubernetes", "performance", "scalability", "etcd", "cloud-native", "data-ingestion", "whitepaper"]
featured_image: "/images/blog/a-new-cluster-every-27-seconds.png"
---

{{< toc >}}

**If you are interested in HariKube's technical details, follow the link.** [[→]](/blog/kubernetes-is-harikubes-query-language-control-protocol-and-application-interface-for-managing-data-streams/)

---

There is a number in our latest study that I keep coming back to. Not the headline number - not 200 Gbps, not 6.67 million writes per second. The number is **27.78 seconds**.

That is how long a half-million-record, etcd-backed Kubernetes cluster survives under the *low end* of the ingestion rates we modeled, under a fixed record-budget replacement policy. Every 27.78 seconds, the cluster reaches its record budget and you need a new one. At the practical ceiling of the model, it is every 11.36 seconds. For a small 10k-record cluster, you are churning through replacements **more than twice per second**.

Let that sink in, because it reframes the entire conversation about Kubernetes at scale: **at record-scale ingestion, you would not be running clusters - you would be manufacturing them.**

<img alt="Toward Record-Scale Data Ingestion at 200 Gbps" src="/images/toward_record-scale_data_ingestion_at_200_gbps_enterprise_edition.jpeg" />

> Today we are publishing the full engineering study behind that number: [*Toward Record-Scale Data Ingestion at 200 Gbps: Horizontally Scaled HariKube Proxy Tier with a Central Metadata Snapshotter*](/whitepapers/toward_record-scale_data_ingestion_at_200_gbps_enterprise_edition/). This post walks through what we found, what it costs, and why it matters for your platform strategy.

## 🚀 What 200 Gbps actually looks like

> ⚠️ **Scope note - raw write performance:** All throughput figures in this post (and in the study behind it) describe **raw write-path performance**: parsing, routing, and persisting payloads. They do **not** include the cost of RBAC authorization, request validation, or admission control, which are out of scope for the model and add overhead on top of the numbers shown here.

Let's start with the headline: what does the modeled architecture sustain at a 20.0 GB/s usable-payload planning target (200 Gbps line rate with operational headroom reserved)?

| Object Size | Sustained Writes/s | Payload Bandwidth | On the Wire (η = 1.08-1.18) |
|---|---|---|---|
| **3 KB** (typical resource manifests) | **6,666,667/s** | 20.0 GB/s | ~172.8-188.8 Gbps |
| **512 KB** (large configs, logs, ML artifacts) | **39,063/s** | 20.0 GB/s | ~172.8-188.8 Gbps |
| **16 MB** (bulk data objects) | **1,250/s** | 20.0 GB/s | ~172.8-188.8 Gbps |

Read that first row again: **6.67 million Kubernetes-object writes per second** - raw writes on the modeled write path, before RBAC, validation, and admission overhead. For calibration, our measured Enterprise multi-database k6 suite already sustains 119.1 req/s across 6 PostgreSQL backends for a full 60 minutes - 429,180 requests, 0% failures, ~4.8× vanilla Kubernetes, which OOM-killed around minute 34. The 200 Gbps study is the scale-out model that carries that measured foundation three orders of magnitude further.

## 🧩 What it takes: the shopping list

The architecture is deliberately boring in its hardware: standard 100 Gbps NICs, a conventional 128-256-core / 1-2 TB RAM / 36-NVMe host envelope, and components you can count on one hand.

| Component | Count | Role | Specification |
|---|---|---|---|
| **HariKube proxy (H)** | 6 (3 KB) / 3 (512 KB, 16 MB) | Parse, route, and write payloads | 128 usable cores each; ≤ ~31.5 Gbps wire per proxy - inside one 100 Gbps NIC |
| **Metadata snapshotter (M)** | 1 | Sole revision-map writer; snapshots/deltas; async durability | Same host class; ~23.3-36.0 cores and ~34.6-37.8 Gbps at the 3 KB extreme |
| **Database targets (TiDB)** | 36 | Bulk payload storage | ~556 MB/s ingestion each - within the documented reference band |
| **NVMe drives (on M)** | 36 | Metadata durability | 384 logical bbolt shards (~10.7 per drive), 300-thread writer pool |

Total: **7-10 commodity-class hosts and 36 database targets** for a workload that would otherwise have you replacing entire Kubernetes clusters every few seconds. The only deliberately centralized piece is M - and centralization is the feature: because exactly one writer assigns global revisions, ordering stays unambiguous no matter how many proxies you add. Scale-out is linear where it should be (parsing, database writes) and single-writer where it must be (revision ordering).

## 🏭 The competition: cluster manufacturing at scale

Now the other side of the ledger. The study's Section 7 models a one-hour 512 KB run and asks the uncomfortable question: what does this workload do to an etcd-based strategy under a record-budget replacement policy?

| 1-Hour Rate (512 KB) | Objects Written | 500k Cluster Lifetime | Replacement Clusters/hr (500k) | Replacement Clusters/hr (10k) |
|---|---|---|---|---|
| 18,000 writes/s (low end) | 64.8M | **27.78 s** | ~130 | ~6,480 |
| 44,000 writes/s (practical max) | 158.4M | **11.36 s** | ~317 | ~15,840 |
| 48,000 writes/s (high end) | 172.8M | **10.42 s** | ~346 | ~17,280 |

Every one of those clusters needs a control plane, node and IP allocation, certificates, and an observability stack - provisioned, secured, and decommissioned, up to **17,280 times per hour**. And the control plane itself is no refuge: because kube-apiserver decodes through the same apimachinery path we benchmarked, even the decode-only floor for these rates is **5-14 large 32-core API server instances** - each still funneling into a single etcd per cluster. At 16 MB, the debate ends before it starts: the object exceeds etcd's 1.5 MiB request cap and can never be stored at all.

## 💾 One hour of data, measured in databases

What does that same hour look like on the HariKube side of the fence? Remarkably calm:

| 1-Hour Rate (512 KB) | Total Payload (1-way) | Per TiDB Target (36 targets) | Context |
|---|---|---|---|
| 18,000 writes/s | 33.18 TB | **0.92 TB** | Routine incremental load |
| 44,000 writes/s | 81.10 TB | **2.25 TB** | Still balanced, still boring |
| 48,000 writes/s | 88.47 TB | **2.46 TB** | ~2% of a 100+ TB target's capacity |

Where the etcd strategy manufactures clusters, HariKube just... writes data. Evenly balanced across 36 targets, the heaviest modeled hour adds ~2.46 TB per database - a capacity-planning footnote, not an operating-model collapse. One hour of record-scale ingestion is roughly **one thirtieth of a modestly provisioned TiDB fleet**.

## 💼 Why this matters to the business

The engineering is interesting; the economics are decisive:

| Business Concern | etcd-Based Strategy | HariKube Two-Tier |
|---|---|---|
| **Infrastructure churn** | 130-17,280 cluster replacements/hour | Zero - one stable platform |
| **Team focus** | Cluster manufacturing operations | Product delivery |
| **Capacity planning** | Per-cluster quotas, constant reprovisioning | Linear: add proxies and DB targets |
| **Data gravity** | Fragmented across thousands of short-lived clusters | Consolidated, queryable, Kubernetes-API native |
| **Cost trajectory** | Super-linear (control planes multiply with data) | Linear with ingestion rate |

- **You keep the Kubernetes API.** HariKube preserves standard Kubernetes API semantics and passes the official conformance suite - your tooling, operators, RBAC, and GitOps pipelines come along unchanged.
- **You stop paying the cluster-churn tax.** Control planes, certificates, IP allocations, and observability stacks that would be provisioned and destroyed thousands of times per hour are simply never created.
- **You scale by addition, not replacement.** Need more throughput? Add a proxy. More storage? Add a database target. The architecture grows by increment, not by forklift.
- **You buy headroom, not heroics.** The 20.0 GB/s target deliberately reserves ~20% of line-rate capacity for the non-modeled realities - TLS, compaction, GC, tail latency - so the plan survives contact with production.
- **You know exactly what the numbers mean.** The modeled figures are raw write-path throughput. RBAC authorization, request validation, and admission webhooks are not part of the model; their cost comes out of the reserved headroom in production.

## 🧪 Realistic paper, honest numbers

One thing you will notice reading the study: **every number carries its epistemic status - and its scope.** The headline throughput is raw write performance: it measures the write path only and explicitly excludes RBAC authorization, validation, and admission control. A "How to Read This Paper" tag system then separates **[MEASURED]** benchmarks (codec timings, the k6 suite) from **[ASSUMED]** planning inputs (SQL framing placeholders, NVMe bbolt behavior) from **[DERIVED]** arithmetic - and an Assumption Register plus a Claim Strength Matrix map every load-bearing claim to the validation gate that will confirm it. Gates 1, 3, and 4 (real driver overhead, 3 KB delta fan-out, NVMe bbolt telemetry) are scheduled first precisely because they carry the most uncertainty.

**We believe this is how infrastructure engineering claims should be published:** the model, the measurements, and the gaps - all in the open, all reproducible. The blog post is optimistic because the architecture earns it; the paper stays realistic because your capacity plan depends on it.

## 🏁 Read the full study

The whitepaper covers the complete mathematical framework, per-proxy and per-database sizing tables, the metadata fan-out mitigations, the bbolt durability arithmetic, and the five-gate empirical validation plan - with every modeled value separated from every measured one.

**Read the full study:** [Toward Record-Scale Data Ingestion at 200 Gbps](/whitepapers/toward_record-scale_data_ingestion_at_200_gbps_enterprise_edition/)

> 💡 **Not a science project or a hobby toy:** HariKube preserves standard Kubernetes API semantics and passes the official conformance suite. The architecture in this study is the scale-out path of the same engine you can install and validate today.

---

### Ready to see what your platform looks like without the 27-second countdown?

Explore our [editions](/editions/), run the [performance challenge](https://github.com/HariKube/kubernetes-performance-challenge/blob/main/README.md) against your own environment, or [get in touch](/contact-us/) to discuss what record-scale ingestion would mean for your architecture.

---

**If you are interested in HariKube's technical details, follow the link.** [[→]](/blog/kubernetes-is-harikubes-query-language-control-protocol-and-application-interface-for-managing-data-streams/)
