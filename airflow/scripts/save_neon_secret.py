"""Save the Neon login as Databricks secrets, so it never appears in the notebook.

Run once on your computer: python airflow/scripts/save_neon_secret.py
Reads DATABRICKS_HOST and DATABRICKS_TOKEN from airflow/.env.
"""
import getpass
import json
import sys
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import unquote, urlsplit

env = {}
for line in (Path(__file__).parents[1] / ".env").read_text(encoding="utf-8-sig").splitlines():
    if "=" in line and not line.lstrip().startswith("#"):
        name, value = line.split("=", 1)
        env[name.strip()] = value.strip().strip("\"'")

if env.get("DATABRICKS_TOKEN", "your_token") in ("", "your_token"):
    sys.exit("Put your real DATABRICKS_TOKEN in airflow/.env first.")


def call(path, body):
    request = urllib.request.Request(
        env["DATABRICKS_HOST"].rstrip("/") + "/api/2.0/secrets/" + path,
        data=json.dumps(body).encode(),
        headers={
            "Authorization": "Bearer " + env["DATABRICKS_TOKEN"],
            "Content-Type": "application/json",
        },
    )
    try:
        urllib.request.urlopen(request, timeout=30).close()
    except urllib.error.HTTPError as error:
        message = error.read().decode(errors="replace")
        if "RESOURCE_ALREADY_EXISTS" not in message:
            sys.exit(f"Databricks error {error.code}: {message}")


url = urlsplit(getpass.getpass("Paste the Neon connection string (it stays hidden), then Enter: ").strip().strip("\"'"))
if url.scheme not in ("postgresql", "postgres") or not (url.hostname and url.username and url.password):
    sys.exit("That should look like postgresql://user:password@host/database")

call("scopes/create", {"scope": "neon"})
for key, value in {
    "jdbc_url": f"jdbc:postgresql://{url.hostname}:{url.port or 5432}{url.path}?sslmode=require",
    "user": unquote(url.username),
    "password": unquote(url.password),
}.items():
    call("put", {"scope": "neon", "key": key, "string_value": value})

print("Saved. The notebook can now log in to Neon.")
