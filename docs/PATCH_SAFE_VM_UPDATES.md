# Patch-safe LiteLLM VM updates

This guide keeps your VM custom patches safe while upstream LiteLLM keeps moving.

## 1) One-time local setup

Your local repo should have:
- `origin` -> your fork (`JaideepCherukuri/litellm`)
- `upstream` -> official repo (`BerriAI/litellm`)

Verify:

```bash
git remote -v
```

## 2) Keep fork in sync with upstream

From local repo root:

```bash
bash scripts/sync_fork_from_upstream.sh main
```

## 3) Put your VM patch in a branch on your fork

Example:

```bash
git checkout -b vm-custom-patches
# make your patch edits
git add .
git commit -m "Apply VM-specific LiteLLM patches"
git push -u origin vm-custom-patches
```

## 4) Deploy that branch on VM (instead of raw pip upgrade)

Copy `scripts/vm_update_from_fork.sh` to VM and run:

```bash
chmod +x vm_update_from_fork.sh
LITELLM_MASTER_KEY="<your-key>" ./vm_update_from_fork.sh https://github.com/JaideepCherukuri/litellm.git vm-custom-patches
```

What this does:
- clones/updates your forked source under `/opt/litellm-src`
- checks out your branch
- installs LiteLLM from that source (`pip install -e ...`)
- restarts `litellm`

## 5) Upgrade flow when upstream changes

1. Sync fork: `bash scripts/sync_fork_from_upstream.sh main`
2. Rebase your patch branch on latest upstream `main`
3. Resolve conflicts locally + test
4. Push patch branch
5. Re-run VM deploy script for patch branch

## 6) Rollback

If deploy fails:
- deploy previous known-good commit/branch with same VM script
- restart service and validate `/v1/models`

## Notes

- Do not patch files directly in site-packages on VM for long-term maintenance.
- Keep secrets in env vars or secure vault, not in git.
