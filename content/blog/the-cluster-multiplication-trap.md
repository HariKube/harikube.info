---
title: "The Cluster Multiplication Trap: Why 'Just Create Another Cluster' Is the Most Expensive Sentence in Kubernetes"
date: 2026-12-08
author: "Richard Kovacs"
description: "Why the 'create a new cluster rule is a symptom?"
categories: ["Technical Leaders", "Platform Engineers"]
tags: ["kubernetes", "multi-cluster", "etcd", "cluster-sprawl", "platform-engineering", "cloud-native", "architecture", "cost-optimization"]
featured_image: "/images/blog/the-cluster-multiplication-trap.png"
---

{{< toc >}}

**If you are interested in HariKube's technical details, follow the link.** [[→]](/blog/kubernetes-is-harikubes-query-language-control-protocol-and-application-interface-for-managing-data-streams/)

---

Somewhere in your organization there is a wiki page, a runbook, or a Terraform module with a rule that reads roughly like this: **when a cluster approaches X thousand objects, provision a new one.** Nobody remembers who chose X. Nobody questions it in the budget review. And every quarter, the platform team quietly adds another cluster to the fleet, another line item to the cloud bill, and another upgrade window to the calendar.

It feels like scaling. **It is actually a tax** - and if you are a provider, an enterprise platform team, or anyone whose platform is built from custom resources - Crossplane compositions and managed resources, Cluster API objects, GitOps Applications, operator CRs - it is probably your single largest hidden operational cost.

## 🔎 The reflex: can't fit it? Split it.

Cluster multiplication is not an edge case. It is the industry default:

- **51% of Kubernetes adopters run more than 20 clusters**, and 37% run more than 100 - with 12% operating over 1,000 clusters ([Komodor 2025 Enterprise Kubernetes Report](https://komodor.com/resources/komodor-2025-enterprise-kubernetes-report/)).
- **65% of organizations use separate clusters as their application separation strategy** - ahead of labels, and second only to namespaces.
- The average organization now runs clusters across **more than 5 different clouds and environments** ([Spectro Cloud 2025 State of Production Kubernetes](https://www.spectrocloud.com/state-of-kubernetes-2025)).

An entire generation of tooling was built around this reflex. Cluster API turned "just create another cluster" into a declarative API; fleet managers made the sprawl enumerable. Neither asks whether the clusters needed to exist.

This is the same pendulum we described in [the great architectural cycle](/blog/the-great-architectural-cycle-and-the-next-wave-just-hit/): when a centralized system hits a ceiling, the industry reflexively fragments it - and pays for the fragmentation in synchronization, glue code, and operational overhead for a decade. **The cluster fleet is the new data silo.**

## 🧠 The science: why the 'X objects' rule exists at all

Let's be fair to the engineers who wrote the rule. **X is real.** But X is not a Kubernetes limit - it is the visible symptom of three compounding bottlenecks buried in the architecture:

- **etcd unscalability.** etcd was designed as a configuration store, not a database. Its default storage quota is **2 GiB**, with **8 GiB** the suggested maximum. Breach it, and etcd does not slow down - it raises an alarm and goes **read-only** (`etcdserver: mvcc: database space exceeded`). Your cluster freezes in place until an operator performs compaction and defragmentation.
- **API server unscalability.** The official Kubernetes scalability envelope tops out at 5,000 nodes, 150,000 pods, and 300,000 containers - and staying inside that envelope requires careful tuning. Under sustained write load, the API server's in-memory watch cache grows unbounded: RAM consumption is O(n) against the number of objects. In [our own benchmark](/blog/harikube-vs-vanilla-kubernetes/), a vanilla 3-node etcd cluster did not degrade gracefully - **the API server was OOM-killed at roughly 26,000 objects**, mid-test.
- **Client-side filtering.** etcd has no server-side selector evaluation. Every filtered list or watch forces the API server to pull the entire dataset out of etcd and filter it in memory. On a large cluster, every `kubectl get` with a label selector is a memory lottery, and every controller with a filtered watch multiplies the load.

> 💡 **Your cluster is already a database - you just call the rows custom resources.** Crossplane turns it into a database of cloud infrastructure. Cluster API turns it into a database of clusters. Every operator you install adds more tables. The 'X objects' rule is simply the moment your database outgrows a configuration store.

So the rule in your wiki is honest engineering: at some object count, this architecture genuinely stops working. **The trap is not the rule. The trap is treating the symptom - forever - instead of the cause.**

## 🧮 The multiplication math

Here is the part that belongs in the budget review. "Just create another cluster" never removes the bottleneck - **it photocopies it.** Every additional cluster multiplies:

| Cost dimension | What each new cluster adds |
|---|---|
| Control plane infrastructure | A 3-node etcd quorum, API servers, controllers, schedulers - running 24/7 regardless of workload |
| Upgrade operations | N clusters × ~3 Kubernetes releases per year = an upgrade calendar that never ends |
| Configuration drift | RBAC, admission policies, network policies - copied, diverging, and quietly rotting per cluster |
| Observability | Duplicated metrics, logging, and alerting stacks, plus the glue to aggregate them |
| Security surface | N times the API endpoints, certificates, and audit pipelines to defend |
| Human cost | On-call rotations, runbooks, and headcount that grow linearly with fleet size |

And now the number that should end the debate. In our performance benchmark, the vanilla cluster died at ~26,000 objects. **HariKube, on the same hardware, completed a run of 215,000 objects and 429,180 requests in a single logical cluster - with zero failures.**

Do the math from the perspective of your SLO:

- **Throughput-focused platforms** can push a vanilla cluster to its breaking point: ~26,000 objects. HariKube's single-cluster run equals **~8 such clusters** worth of state.
- **Latency-sensitive platforms** cannot afford to run anywhere near the crash point. Filtering is O(n), so vanilla latency degrades roughly linearly with object count - p95 already sat at **2.82 seconds** at 26,000 objects. Holding a ~1 second p95 SLO caps a vanilla cluster at roughly **10,000 objects**. Against that ceiling, HariKube's run equals **20+ clusters** - collapsed into one.

> 💡 **One logical cluster, 8 to 20+ clusters' worth of state.** Not a projection, not a roadmap item - a measured benchmark result you can [reproduce yourself](https://github.com/HariKube/kubernetes-performance-challenge/blob/main/README.md).

## 🧭 The alternative: fix the state layer, not the cluster count

The way out of the trap is not a better cluster provisioning pipeline, a shinier fleet manager, or more platform engineers. **It is removing the bottleneck that forced the multiplication in the first place.**

HariKube replaces etcd with production-grade databases - PostgreSQL, MySQL, and [more](/docs/overview/#-supported-databases) - and changes the architecture at exactly the three points where vanilla Kubernetes breaks:

- **Storage built for volume:** database backends with no 2 GiB quota and no read-only freeze, sharded by resource type and namespace across parallel databases.
- **Storage-side filtering:** selectors are evaluated in SQL - the layer that was literally built for this - instead of in API server memory.
- **A bounded API server:** no unbounded watch cache, no O(n) memory growth, no mid-test OOM kill.

From the outside, nothing changes. It is the same Kubernetes API, the same clients, the same YAML. Your developers never know the difference. **Your finance department will.**

## 🎯 What this means for platform teams

If you run Kubernetes as a service, manage a fleet that hosts internal platforms, or operate a custom-resource-heavy control plane, **cluster count is your unit of cost - and your unit of margin.** Every cluster you avoid creating is a control plane you don't operate, an upgrade you don't schedule, and an on-call page that never fires. And if your product is provisioning clusters - Cluster API shops, this is you - every cluster you *don't* have to manage is pure margin.

The question is no longer "how do we manage 100 clusters more efficiently?" **It is "why do we have 100 clusters at all?"** When the state layer scales, consolidation stops being a risk and becomes the obvious move: fewer, larger logical clusters, one observability plane, one policy surface, one upgrade train.

> ✅ HariKube isn't a Kubernetes-inspired API or a custom control plane that happens to look like Kubernetes. It is designed to preserve Kubernetes API semantics and has passed the Kubernetes conformance test suite - **347 passing conformance tests** across the critical sig suites. Test it today.

## 🏁 The trap is optional

The era of treating cluster multiplication as an inevitable law of physics is over. The 'X objects' rule was never a property of Kubernetes - it was a property of a configuration store being asked to do a database's job.

**Test out HariKube** [today](/editions/), explore our [open-core edition](https://github.com/HariKube/harikube/releases/tag/release-v0.16.3), or benchmark your platform against our [performance suite](https://github.com/HariKube/kubernetes-performance-challenge/blob/main/README.md) and measure how many clusters your organization is maintaining out of habit rather than necessity.

---

**If you are interested in HariKube's technical details, follow the link.** [[→]](/blog/kubernetes-is-harikubes-query-language-control-protocol-and-application-interface-for-managing-data-streams/)
