#!/usr/bin/env python3
"""Small SQLite asset catalog CLI for Max Animation Maker (Phase 4).

Only Python's standard library is used. All commands print a single JSON
document so the GDScript AssetCatalog wrapper can parse the result reliably.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sqlite3
import sys
from pathlib import Path
from typing import Any, Iterable

SCHEMA = """
CREATE TABLE IF NOT EXISTS assets (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    category TEXT,
    style TEXT,
    tags TEXT,
    bbox_x REAL,
    bbox_y REAL,
    bbox_z REAL,
    path TEXT,
    license TEXT,
    source TEXT,
    meta TEXT
);
CREATE TABLE IF NOT EXISTS meta (
    key TEXT PRIMARY KEY,
    value TEXT
);
CREATE INDEX IF NOT EXISTS idx_assets_style ON assets(style);
CREATE INDEX IF NOT EXISTS idx_assets_category ON assets(category);
"""

COLUMN_KEYS = {
    "id", "name", "category", "style", "tags", "bounding_box",
    "path", "license", "source",
}


class JsonArgumentParser(argparse.ArgumentParser):
    def error(self, message: str) -> None:  # pragma: no cover - CLI guard
        raise ValueError(message)


def _json_error(message: str, valid_values: Iterable[Any] | None = None) -> dict[str, Any]:
    return {"ok": False, "error": message, "valid_values": list(valid_values or [])}


def _connect(db_path: str) -> sqlite3.Connection:
    path = Path(db_path).expanduser()
    if path.parent and str(path.parent) not in ("", "."):
        path.parent.mkdir(parents=True, exist_ok=True)
    connection = sqlite3.connect(str(path))
    connection.row_factory = sqlite3.Row
    return connection


def _init_schema(connection: sqlite3.Connection) -> None:
    connection.executescript(SCHEMA)
    connection.commit()


def _load_seed(seed_path: str) -> list[dict[str, Any]]:
    path = Path(seed_path)
    if not path.is_file():
        raise ValueError(f"Seed file not found: {seed_path}")
    raw = path.read_text(encoding="utf-8")
    data = json.loads(raw)
    if isinstance(data, dict):
        items = data.get("items", [])
    elif isinstance(data, list):
        items = data
    else:
        raise ValueError("Seed must be an array or an object with an 'items' array.")
    if not isinstance(items, list):
        raise ValueError("Seed 'items' must be an array.")
    return [item for item in items if isinstance(item, dict)]


def _normalise_tags(value: Any) -> list[str]:
    if isinstance(value, list):
        return [str(item) for item in value]
    if isinstance(value, str):
        try:
            parsed = json.loads(value)
            if isinstance(parsed, list):
                return [str(item) for item in parsed]
        except Exception:
            pass
        return [part.strip() for part in value.split(",") if part.strip()]
    return []


def _normalise_bbox(value: Any) -> list[float]:
    if isinstance(value, (list, tuple)) and len(value) == 3:
        try:
            return [float(value[0]), float(value[1]), float(value[2])]
        except (TypeError, ValueError):
            pass
    return [0.0, 0.0, 0.0]


def _item_from_row(row: sqlite3.Row) -> dict[str, Any]:
    extra: dict[str, Any] = {}
    raw_meta = row["meta"]
    if raw_meta:
        try:
            parsed = json.loads(raw_meta)
            if isinstance(parsed, dict):
                extra = parsed
        except Exception:
            extra = {}
    item: dict[str, Any] = {
        "id": row["id"],
        "name": row["name"],
        "category": row["category"] or "",
        "style": row["style"] or "",
        "bounding_box": [float(row["bbox_x"] or 0.0), float(row["bbox_y"] or 0.0), float(row["bbox_z"] or 0.0)],
        "path": row["path"] or "",
        "license": row["license"] or "",
        "source": row["source"] or "",
        "tags": _normalise_tags(row["tags"]),
    }
    item.update(extra)
    return item


def _upsert_item(connection: sqlite3.Connection, item: dict[str, Any]) -> None:
    asset_id = str(item.get("id", "")).strip()
    name = str(item.get("name", "")).strip()
    if not asset_id:
        raise ValueError("Asset 'id' is required.")
    if not name:
        raise ValueError(f"Asset '{asset_id}' is missing a name.")
    bbox = _normalise_bbox(item.get("bounding_box"))
    tags = _normalise_tags(item.get("tags"))
    extra = {key: value for key, value in item.items() if key not in COLUMN_KEYS}
    connection.execute(
        """
        INSERT INTO assets (id, name, category, style, tags, bbox_x, bbox_y, bbox_z, path, license, source, meta)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            category = excluded.category,
            style = excluded.style,
            tags = excluded.tags,
            bbox_x = excluded.bbox_x,
            bbox_y = excluded.bbox_y,
            bbox_z = excluded.bbox_z,
            path = excluded.path,
            license = excluded.license,
            source = excluded.source,
            meta = excluded.meta
        """,
        (
            asset_id,
            name,
            str(item.get("category", "")),
            str(item.get("style", "")),
            json.dumps(tags, ensure_ascii=False),
            bbox[0], bbox[1], bbox[2],
            str(item.get("path", "")),
            str(item.get("license", "")),
            str(item.get("source", "")),
            json.dumps(extra, ensure_ascii=False),
        ),
    )


def cmd_init(args: argparse.Namespace) -> dict[str, Any]:
    connection = _connect(args.db)
    try:
        _init_schema(connection)
        seed_path = Path(args.seed)
        if not seed_path.is_file():
            return _json_error(f"Seed file not found: {args.seed}")
        raw = seed_path.read_bytes()
        digest = hashlib.sha256(raw).hexdigest()
        existing = connection.execute("SELECT value FROM meta WHERE key = 'seed_hash'").fetchone()
        count = int(connection.execute("SELECT COUNT(*) AS count FROM assets").fetchone()["count"])
        seeded = 0
        if existing is not None and str(existing["value"]) == digest and count > 0:
            return {
                "ok": True,
                "changed": False,
                "seeded": 0,
                "asset_count": count,
                "seed_hash": digest,
            }
        items = _load_seed(args.seed)
        for item in items:
            _upsert_item(connection, item)
            seeded += 1
        connection.execute(
            "INSERT INTO meta (key, value) VALUES ('seed_hash', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
            (digest,),
        )
        connection.execute(
            "INSERT INTO meta (key, value) VALUES ('seed_path', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
            (str(seed_path),),
        )
        connection.commit()
        count = int(connection.execute("SELECT COUNT(*) AS count FROM assets").fetchone()["count"])
        return {
            "ok": True,
            "changed": True,
            "seeded": seeded,
            "asset_count": count,
            "seed_hash": digest,
        }
    finally:
        connection.close()


def _tokenize(query: str) -> list[str]:
    return re.findall(r"[a-z0-9_]+", query.lower())


def _score_item(item: dict[str, Any], tokens: list[str]) -> int | None:
    if not tokens:
        return 0
    name = str(item.get("name", "")).lower()
    tags = [str(tag).lower() for tag in item.get("tags", [])]
    score = 0
    for token in tokens:
        if token in name:
            score += 3
        elif any(token in tag or tag in token for tag in tags):
            score += 2
        else:
            return None
    return score


def cmd_search(args: argparse.Namespace) -> dict[str, Any]:
    query = args.query or ""
    style = args.style
    category = args.category
    max_size = args.max_size
    params_file = getattr(args, "params_file", None)
    if params_file:
        try:
            raw_params = json.loads(Path(params_file).read_text(encoding="utf-8"))
        except Exception as exc:
            return _json_error(f"Invalid search params file: {exc}")
        if not isinstance(raw_params, dict):
            return _json_error("Search params file must contain a JSON object.")
        query = str(raw_params.get("query", ""))
        style = raw_params.get("style")
        category = raw_params.get("category")
        max_size = raw_params.get("max_size")
    if not Path(args.db).is_file():
        return _json_error(f"Catalog database not found: {args.db}")
    connection = _connect(args.db)
    try:
        _init_schema(connection)
        sql = "SELECT * FROM assets"
        clauses: list[str] = []
        params: list[Any] = []
        if style:
            clauses.append("lower(style) = lower(?)")
            params.append(str(style))
        if category:
            clauses.append("lower(category) = lower(?)")
            params.append(str(category))
        if max_size is not None:
            clauses.append("MAX(bbox_x, bbox_z) <= ?")
            params.append(float(max_size))
        if clauses:
            sql += " WHERE " + " AND ".join(clauses)
        rows = connection.execute(sql, params).fetchall()
    finally:
        connection.close()
    tokens = _tokenize(query)
    scored: list[tuple[int, dict[str, Any]]] = []
    for row in rows:
        item = _item_from_row(row)
        score = _score_item(item, tokens)
        if score is None:
            continue
        scored.append((score, item))
    scored.sort(key=lambda pair: (-pair[0], str(pair[1].get("name", "")).lower(), str(pair[1].get("id", ""))))
    items = [item for _, item in scored]
    return {"ok": True, "items": items, "count": len(items)}


def cmd_get(args: argparse.Namespace) -> dict[str, Any]:
    if not Path(args.db).is_file():
        return _json_error(f"Catalog database not found: {args.db}")
    connection = _connect(args.db)
    try:
        _init_schema(connection)
        row = connection.execute("SELECT * FROM assets WHERE id = ?", (args.id,)).fetchone()
    finally:
        connection.close()
    if row is None:
        return _json_error(f"Asset not found: {args.id}", [])
    return {"ok": True, "item": _item_from_row(row)}


def cmd_upsert(args: argparse.Namespace) -> dict[str, Any]:
    raw_json = getattr(args, "json", None)
    json_file = getattr(args, "json_file", None)
    try:
        if json_file:
            raw_json = Path(json_file).read_text(encoding="utf-8")
        item = json.loads(raw_json)
    except Exception as exc:
        return _json_error(f"Invalid JSON for upsert: {exc}")
    if not isinstance(item, dict):
        return _json_error("--json must contain a JSON object.")
    connection = _connect(args.db)
    try:
        _init_schema(connection)
        _upsert_item(connection, item)
        connection.commit()
        row = connection.execute("SELECT * FROM assets WHERE id = ?", (str(item.get("id", "")),)).fetchone()
    finally:
        connection.close()
    return {"ok": True, "item": _item_from_row(row) if row is not None else item}


def build_parser() -> JsonArgumentParser:
    parser = JsonArgumentParser(prog="catalog_cli.py", description="Max Animation Maker SQLite asset catalog")
    sub = parser.add_subparsers(dest="command", required=True)

    init_parser = sub.add_parser("init", help="create schema and seed the catalog idempotently")
    init_parser.add_argument("--db", required=True)
    init_parser.add_argument("--seed", required=True)
    init_parser.set_defaults(func=cmd_init)

    search_parser = sub.add_parser("search", help="search catalog items")
    search_parser.add_argument("--db", required=True)
    search_parser.add_argument("--query", default="")
    search_parser.add_argument("--style")
    search_parser.add_argument("--max-size", type=float, dest="max_size")
    search_parser.add_argument("--category")
    search_parser.add_argument("--params-file", dest="params_file", help="optional JSON object with query/style/category/max_size")
    search_parser.set_defaults(func=cmd_search)

    get_parser = sub.add_parser("get", help="get one asset by id")
    get_parser.add_argument("--db", required=True)
    get_parser.add_argument("--id", required=True)
    get_parser.set_defaults(func=cmd_get)

    upsert_parser = sub.add_parser("upsert", help="insert or update one asset JSON object")
    upsert_parser.add_argument("--db", required=True)
    upsert_source = upsert_parser.add_mutually_exclusive_group(required=True)
    upsert_source.add_argument("--json")
    upsert_source.add_argument("--json-file", dest="json_file")
    upsert_parser.set_defaults(func=cmd_upsert)
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    try:
        args = parser.parse_args(argv)
        result = args.func(args)
    except Exception as exc:  # keep stdout machine-readable even on errors
        result = _json_error(str(exc))
    print(json.dumps(result, ensure_ascii=False))
    return 0 if bool(result.get("ok", False)) else 1


if __name__ == "__main__":
    sys.exit(main())
