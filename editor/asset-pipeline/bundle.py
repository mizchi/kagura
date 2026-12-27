"""Portable, versioned factory outputs. Identity is the digest of manifest.json bytes."""
from dataclasses import dataclass
from hashlib import sha256
import json
import os
from pathlib import Path
import tempfile
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile, ZipInfo


FORMAT = "kagura.asset/1"


def digest(data):
    return sha256(data).hexdigest()


def json_bytes(value):
    return (json.dumps(value, sort_keys=True, ensure_ascii=False, allow_nan=False,
                       separators=(",", ":")) + "\n").encode()


@dataclass
class Asset:
    manifest: dict
    files: dict
    raw_manifest: bytes

    @property
    def id(self):
        return digest(self.raw_manifest)

    def ref(self):
        return {"kind": self.manifest["kind"], "sha256": self.id}


def publish(store, kind, files, meta, producer, inputs, params):
    manifest = {
        "format": FORMAT, "kind": kind, "metadata": meta,
        "files": [{"name": name, "sha256": digest(data)} for name, data in files.items()],
        "provenance": {"producer": producer, "inputs": inputs, "parameters": params},
    }
    return store_asset(store, Asset(manifest, files, json_bytes(manifest)))


def store_asset(store, asset):
    raw, files = asset.raw_manifest, asset.files
    path = Path(store) / (digest(raw) + ".kasset")
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        temp = Path(tmp.name)
    try:
        with ZipFile(temp, "w", compression=ZIP_STORED) as archive:
            for name, data in [("manifest.json", raw), *files.items()]:
                # The manifest identifies the uncompressed payload. Keep PNGs
                # and small assets as-is, compress large flipbook recipes.
                method = ZIP_DEFLATED if name == "recipe.json" and len(data) >= 4096 else ZIP_STORED
                archive.writestr(ZipInfo(name), data, compress_type=method)
        try:
            os.link(temp, path)
        except FileExistsError:
            if load(path, asset.manifest["kind"]).id != digest(raw):
                raise ValueError(f"{path}: object identity mismatch")
    finally:
        temp.unlink(missing_ok=True)
    return path


def load(path, expected=None):
    with ZipFile(path) as archive:
        raw = archive.read("manifest.json")
        man = json.loads(raw)
        if man["format"] != FORMAT or not isinstance(man["kind"], str):
            raise ValueError(f"{path}: unsupported manifest")
        if expected and man["kind"] != expected:
            raise ValueError(f"{path}: expected {expected}, got {man['kind']}")
        for key in ("metadata", "provenance"):
            if not isinstance(man[key], dict):
                raise ValueError(f"{path}: invalid {key}")
        prov = man["provenance"]
        if not isinstance(prov.get("producer"), str) or not all(
            isinstance(prov.get(key), dict) for key in ("inputs", "parameters")
        ):
            raise ValueError(f"{path}: incomplete provenance")
        names = [entry["name"] for entry in man["files"]]
        declared = ["manifest.json", *names]
        if len(set(declared)) != len(declared) or sorted(declared) != sorted(archive.namelist()):
            raise ValueError(f"{path}: duplicate or undeclared member")
        files = {}
        for entry in man["files"]:
            name = entry["name"]
            if not name or name.startswith("/") or "\\" in name or any(
                part in ("", ".", "..") for part in name.split("/")
            ):
                raise ValueError(f"{path}: invalid member name")
            data = archive.read(name)
            if digest(data) != entry["sha256"]:
                raise ValueError(f"{path}: digest mismatch for {name}")
            files[name] = data
    return Asset(man, files, raw)
