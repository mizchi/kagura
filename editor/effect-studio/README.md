# Effect Studio

Kagura 上で AI 編集前提の timeline-driven effect を作る workspace です。

- ドキュメント形式と再生処理は [effect_doc.mbt](effect_doc.mbt) と [effect_runtime.mbt](effect_runtime.mbt) にある。
- editor example: `editor/effect-studio/examples/effect_studio`
- todo: `editor/effect-studio/TODO.md`

最初の実装は `effect document -> runtime plan -> timeline view -> particle preview` の 4 層です。

起動:

```sh
just dev effect_studio
```

workspace 確認:

```sh
just effect-studio-ci
```

E2E:

```sh
just effect-studio-e2e
```
