# Browser setup

One browser per identity, so sign-ins never collide.

| Browser | Account      | Used for                                                        |
| ------- | ------------ | --------------------------------------------------------------- |
| Chrome  | `jeepatelaz` | Azure portal, Entra, PIM, Grafana, Argo CD, Airflow, Databricks |
| Edge    | `jeepatel`   | Azure DevOps, docs, tickets, everyday work                      |

## Setup

1. Chrome: sign in only as `jeepatelaz`. Edge: sign in only as `jeepatel`.
2. Generate importable bookmark files from the JSON sources:

   ```bash
   python3 build-bookmarks.py bookmarks.chrome.local.json
   python3 build-bookmarks.py bookmarks.edge.local.json
   ```

3. Import each HTML file into its browser (`Ctrl+Shift+O` > menu > Import bookmarks).

## Files

- `build-bookmarks.py`: converts bookmark JSON to the Netscape HTML format both browsers import.
- `bookmarks.example.json`: public-safe sample.
- `bookmarks.*.local.json` and generated `*.html`: contain internal LogixHealth hostnames, so they are gitignored because this repository is public. Keep them in the private `secrets` repository.

The internal URLs come from the `infrastructure` repository (Airflow environments, Argo CD, Azure Managed Grafana, Azure DevOps projects). Re-harvest with `git grep` there when endpoints change.
