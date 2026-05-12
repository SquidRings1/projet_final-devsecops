# Service Level Indicators (SLI) & Objectives (SLO)

This document defines the SLIs we measure on the GoCyc stack and the SLOs we target.

## Definitions

- **SLI** (Service Level Indicator) — a measurable signal of service quality.
- **SLO** (Service Level Objective) — the target value or range an SLI should stay within.

All SLIs are collected by the **Prometheus** + **Loki** stack on the dedicated monitoring host, and visualized in **Grafana** at `https://monitoring.exegide.com`.

---

## SLIs in production

| # | SLI | What it measures | Source | SLO target (dev) | Where to see it |
|---|---|---|---|---|---|
| 1 | **Availability — api** | % of HTTP requests on `api.exegide.com` not failing with 5xx | nginx logs in Loki | **≥ 99 %** over 24h | Security dashboard → HTTP status rate |
| 2 | **Availability — admin** | Same, on `admin.exegide.com` | nginx logs in Loki | **≥ 99 %** over 24h | Security dashboard → HTTP status rate |
| 3 | **5xx error rate** | server errors / total requests, 5-min window | nginx logs in Loki | **< 1 %** | Security dashboard → 5xx stat panel |
| 4 | **4xx error rate** | client errors / total requests, 5-min window | nginx logs in Loki | **< 5 %** (excluding healthchecks) | Security dashboard → 4xx stat panel |
| 5 | **Auth failure rate** | failed login/register attempts per hour | nginx logs in Loki, filtered by auth paths | **< 50 / hour** (above = brute-force suspicion) | Security dashboard → Auth failures panel |
| 6 | **Rate-limit triggers** | requests returning 429 per hour | nginx logs in Loki | **< 100 / hour** | Security dashboard → 429 stat panel |
| 7 | **Container CPU usage** | per-container CPU saturation | cAdvisor → Prometheus | **< 80 %** sustained | cAdvisor dashboard + Security dashboard |
| 8 | **Container memory usage** | per-container working-set memory | cAdvisor → Prometheus | **< 85 %** of task definition limit | cAdvisor dashboard + Security dashboard |
| 9 | **RDS connections** | active client connections to RDS | RDS Enhanced Monitoring (future) | **< 30** | (not yet wired) |
| 10 | **Container freshness** | seconds since container start | `container_start_time_seconds` (cAdvisor) | unexpected restart = potential crashloop | cAdvisor dashboard |

---

## Detail per SLI

### 1 & 2 — Availability per service

**Formula** (LogQL):
```
1 - (
  sum(count_over_time({job="docker"} |= "status" | json | status >= 500 [24h]))
  /
  sum(count_over_time({job="docker"} |= "status" | json [24h]))
)
```

**Why this matters:** core promise of the service. If api/admin returns 5xx on >1% of requests, users are visibly impacted.

**Healthcheck contribution:** the Dockerfile `HEALTHCHECK` hits `/healthz` every 30s. These requests show in nginx logs as 200s, contributing to the availability denominator. Acceptable bias since the same healthcheck pattern runs on both services.

### 3 — 5xx error rate

**Formula:**
```
sum(rate({job="docker"} |= "status" | json | status >= 500 [5m]))
/
sum(rate({job="docker"} |= "status" | json [5m]))
```

**Why this matters:** spikes indicate code regressions, DB outages, or capacity issues.

### 4 — 4xx error rate

**Formula:**
```
sum(rate({job="docker"} |= "status" | json | status >= 400 | status < 500 [5m]))
/
sum(rate({job="docker"} |= "status" | json [5m]))
```

**Why this matters:** sustained 4xx beyond noise (404s for `/favicon.ico` etc.) suggests broken clients or scanner activity.

### 5 — Auth failure rate

**Formula:**
```
sum(count_over_time(
  {job="docker"} |= "status"
  | json
  | path =~ "/(api/)?(auth/)?(login|register).*|/admin/login.*"
  | status >= 400 | status < 500
  [1h]
))
```

**Why this matters:** the primary brute-force / credential-stuffing signal. We rate-limit auth endpoints (10/min via Laravel `throttle:auth` middleware), so legitimate failures are bounded.

### 6 — Rate-limit triggers (HTTP 429)

**Formula:**
```
sum(count_over_time({job="docker"} |= "status" | json | status = 429 [1h]))
```

**Why this matters:** confirms the rate-limit middleware is engaging when it should. A spike correlates with an attempted attack (good = rate-limit is working).

### 7 — Container CPU usage

**Formula (PromQL):**
```
sum by (name) (rate(container_cpu_usage_seconds_total{name=~".+"}[5m])) * 100
```

**Why this matters:** sustained high CPU indicates a runaway request loop, infinite recursion, or insufficient task capacity.

### 8 — Container memory usage

**Formula:**
```
container_memory_working_set_bytes{name=~".+"} / 1024 / 1024
```

**Why this matters:** approaching the task definition limit (256 MB for admin, 1024 MB for api) means OOM kill is imminent. Pre-emptive alert before user-visible crash.

### 10 — Container freshness / restart detection

**Formula:**
```
time() - container_start_time_seconds{name=~".+"}
```

**Why this matters:** a container that just restarted unexpectedly = either a deploy (planned) or a crashloop (unplanned). Correlated with 5xx rate, this distinguishes the two.

---

## Currently not measured (acknowledged gaps)

- **Latency p95 / p99** — nginx logs include `$request_time` but we don't parse it into a histogram. Would need either a Prometheus exporter from nginx (`nginx-prometheus-exporter`) or a Loki recording rule.
- **DB connection saturation** — RDS Enhanced Monitoring or Performance Insights would expose this. Not enabled in dev (cost).
- **Mobile API error rate by endpoint** — would need to split the auth failure rate by path label.

These are documented for the report's "future hardening" section.

---

## Alerting (planned, not yet wired)

Grafana's built-in Alerting can fire on these SLIs. Suggested first rules:

- **Page**: 5xx rate > 5 % for 5 minutes
- **Page**: auth failures > 200/hour (definite attack signal)
- **Warn**: container CPU > 80 % for 10 minutes
- **Warn**: container memory > 85 % for 5 minutes
- **Warn**: container restart count delta > 0 in the last 15 minutes (unexpected restart)

Channels: Slack webhook + email. Not configured yet — listed as future hardening.
