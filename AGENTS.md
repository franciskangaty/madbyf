# AGENTS.md: madbyf

Read in this order, then work only through the `job` skill.
1. Run `agent/find-central.sh`; it prints the folder of the central repo (`<central>` below).
2. `<central>/skills/README.md` and the skills: job, setup-service, configure-service, testing.
3. `agent/service.md`.
4. `agent/jobs/lists/`: take the next unfinished job only, and read its brief in `<central>`.

## Always
- Plan first and wait for `Status: approved` in `agent/jobs/plan-feedback/`.
- Never write in `agent/jobs/verification/`.
- Never edit the central repo from here, or a path in `agent/protected-paths.txt` outside an approved job (otherwise PROPOSE).
- Not decided yet? Put it under "Open questions" in the plan.
- Vault and Kafka are defined only here (`system/compose.yml`).
- System tests cover service state and integrations; each service keeps its own endpoint tests.
- Only test values in seed files and `system/test.env`, never real secrets.

## Git
- Never commit or push to `main`.
- One branch per job, from `main`: `<feature>/<ref>-<slug>`.
- Open a pull request into `main`. Only the owner merges.
- Never force-push a shared branch or change `.github/`.
