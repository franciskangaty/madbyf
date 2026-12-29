# madbyf

System repository holding the other Madbyf repositories.

**Stack:** Git submodules, Docker Compose (Vault, Kafka), system tests

## Repositories

| Repository | Purpose |
|---|---|
| `madbyf-ai` | Central skills, standards, job templates, scripts and examples. |
| `madbyf-auth` | Spring Boot 4 authorization server: users, groups, policies, governance and authentication. |
| `madbyf-marketing` | Manages publications (blogs, articles), projects, portfolios and support services. |
| `madbyf-sis` | A trimmed school system; roles, assets, buildings, health and similar are managed by other services. |
| `madbyf-search` | Unified, central search service for Madbyf services. |
| `madbyf-storage` | File upload and download, and image vector indexing. |
| `madbyf-estate` | Manages estates: land, buildings, rooms and their use. |
| `madbyf-health` | Manages health records and health services. |
| `madbyf-inventory` | Manages stock and items; refers to estate locations by id only. |
| `madbyf-asset` | Manages the asset register and the life cycle of assets. |
| `madbyf-communication` | All forms of communication: messaging, video, broadcast, status and more. |
| `madbyf-web` | TanStack Start web app of the Madbyf institution: projects and project advertising, learning, and the blogs and articles of the institution (the "madbyf" super group in the auth service). |
| `ratel-core` | Flutter package with the logic, state, theme, widgets and features shared by the Ratel apps. |
| `ratel` | All-in-one cross-platform app giving users partial access to all services. |
| `ratel-lims` | All-in-one cross-platform school system app. |
| `ratel-inventory` | Cross-platform app for inventory and stock management. |
| `ratel-shop` | Cross-platform shopping app. |
| `ratel-synapse` | All-in-one cross-platform communication app. |
| `ratel-admin` | Cross-platform app to manage policies, resources and admin authorization and access. |
| `ratel-estate` | Cross-platform app for estate management. |
| `ratel-communication` | Cross-platform client for the communication service. |

## Getting started

```bash
git submodule update --init --recursive
scripts/infra.sh up        # vault and kafka
scripts/system-test.sh     # full-system test
scripts/infra.sh down
```

## Working with agents

The shared skills and standards are in [madbyf-ai](https://github.com/franciskangaty/madbyf-ai). `AGENTS.md` holds this repository's rules, and `agent/find-central.sh` locates the skills.

Jobs are tracked in `agent/jobs/`, in the order of `agent/jobs/lists/`:

| Step | Who | Folder |
|---|---|---|
| Analyze and plan | agent | `analysis/`, `plans/` |
| Feedback | you | `plan-feedback/` (write `Status: approved`) |
| Implement and test | agent | `implementation/`, `tests/` |
| Feedback | you | `implementation-feedback/` |
| Verify | you only | `verification/` |
