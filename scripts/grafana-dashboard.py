#!/usr/bin/env python3
"""Grafana dashboard JSON -> ConfigMap YAML for the dashboard sidecar (docs/monitoring.md).
  grafana-dashboard.py <name> <dashboard.json>            > kubernetes/apps/monitoring/dashboard-<name>.yaml
  grafana-dashboard.py --preview <name> <dashboard.json>  | kubectl apply --server-side -f -
Datasource placeholders (${DS_...}) of grafana.com exports are pointed at VictoriaMetrics."""
import json, re, sys

import yaml


class Literal(str):
    pass


yaml.add_representer(Literal, lambda d, s: d.represent_scalar("tag:yaml.org,2002:str", s, style="|"))

args = sys.argv[1:]
preview = args[0] == "--preview" if args else False
if preview:
    args = args[1:]
if len(args) != 2:
    sys.exit(__doc__)
name, path = args
text = open(path).read()
text = re.sub(r"\$\{DS_EXPRESSION\}", "__expr__", text)
text = re.sub(r"\$\{DS_[A-Z0-9_]+\}", "VictoriaMetrics", text)
dash = json.loads(text)
dash.pop("__inputs", None)
dash["id"] = None
meta = {"name": f"dashboard-preview-{name}" if preview else f"dashboard-{name}", "namespace": "monitoring",
        "labels": {"grafana_dashboard": "1"}}
if preview:
    meta["annotations"] = {"grafana_folder": "Preview"}
    dash["uid"] = ("preview-" + str(dash.get("uid") or name))[:40]
    dash["title"] = "Preview: " + str(dash.get("title") or name)
body = json.dumps(dash, indent=1, ensure_ascii=False)
body = "\n".join(l.rstrip() for l in body.split("\n")) + "\n"
print("---")
print(yaml.dump({"apiVersion": "v1", "kind": "ConfigMap", "metadata": meta, "data": {f"{name}.json": Literal(body)}},
                sort_keys=False, width=1 << 20, allow_unicode=True), end="")
