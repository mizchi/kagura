///|
test "distribution excludes IQR outliers while retaining the full mean" {
  let summary = summarize_numeric([8.1, 8.4, 8.5, 8.7, 9.0, 205.2])
  assert_eq(field(summary, "p50"), Json(8.7))
  assert_eq(field(summary, "trimmedMean"), Json(8.54))
  assert_eq(field(summary, "outlierCount"), Json(1))
  assert_eq(field(summarize_numeric([]), "mean"), Json(0.0))
}

///|
test "CPU accounting preserves absent counters and merges call sites" {
  let result = cpu_per_frame({
    "before": { "TaskDuration": 1 },
    "after": { "TaskDuration": 2 },
    "frames": 2,
  })
  assert_eq(field(result, "TaskDuration"), Json(500.0))
  assert_eq(field(result, "ScriptDuration"), Json::null())
  let profile : Json = {
    "nodes": [
      {
        "id": 1,
        "callFrame": {
          "functionName": "upload",
          "url": "gfx.js",
          "lineNumber": 12,
        },
      },
      {
        "id": 2,
        "callFrame": {
          "functionName": "upload",
          "url": "gfx.js",
          "lineNumber": 12,
        },
      },
    ],
    "samples": [1, 2],
    "timeDeltas": [100, 300],
  }
  let rows = array(summarize_cpu(profile))
  assert_eq(rows.length(), 1)
  assert_eq(field(rows[0], "selfMs"), Json(0.4))
  assert_eq(field(rows[0], "line"), Json(13.0))
}

///|
test "budget uses complete intervals and independent engine phases" {
  let summary = summarize_frame_load(
    [
      {
        "frame": 10,
        "frameDelta": 1,
        "rafMs": 90,
        "updateMs": 0,
        "drawCallbackMs": 5,
        "renderCommandsMs": 5,
        "renderCpuMs": 4,
        "gpuFrameMs": 90,
      },
      {
        "frame": 12,
        "frameDelta": 2,
        "rafMs": 100,
        "updateMs": 5,
        "drawCallbackMs": 7,
        "renderCommandsMs": 3,
      },
      {
        "frame": 13,
        "frameDelta": 1,
        "rafMs": 10,
        "updateMs": 0,
        "drawCallbackMs": null,
        "renderCommandsMs": 3,
      },
      { "frame": 14, "frameDelta": 1, "rafMs": 11 },
    ],
    100,
  )
  let load = field(summary, "frameLoad")
  assert_eq(field(load, "skippedSubmissions"), Json(1))
  let interval = field(load, "interval")
  assert_eq(field(interval, "observations"), Json(2))
  assert_eq(field(interval, "overBudget"), Json(1))
  assert_eq(field(interval, "worstFrame"), Json(14))
  let engine = field(load, "engineCpu")
  assert_eq(field(engine, "observations"), Json(2))
  assert_eq(field(engine, "overBudgetPct"), Json(50))
  assert_eq(field(engine, "worstFrame"), Json(12))
  assert_eq(field(engine, "maxMs"), Json(15))
  assert_eq(field(field(load, "worstEnginePhases"), "drawCallbackMs"), Json(7))
}

///|
test "one incomplete sample has no measured interval or engine time" {
  let reply = summarize_frame_load(
    [{ "frame": 7, "frameDelta": 1, "rafMs": 1, "gpuFrameMs": null }],
    60,
  )
  let load = field(reply, "frameLoad")
  assert_eq(field(field(load, "engineCpu"), "overBudgetPct"), Json::null())
  assert_eq(field(field(load, "interval"), "observations"), Json(0))
  assert_eq(field(load, "worstEnginePhases"), Json::null())
  assert_eq(field(field(reply, "timings"), "gpuFrameMs"), Json::null())
}
