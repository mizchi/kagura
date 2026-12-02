///|
priv struct BudgetSamples {
  values : Array[Double]
  mut over : Int32
  mut worst_ms : Double
  mut worst_frame : Json
}

///|
fn BudgetSamples::new() -> BudgetSamples {
  { values: [], over: 0, worst_ms: -1.0, worst_frame: Json::null(), }
}

///|
fn BudgetSamples::observe(
  self : BudgetSamples,
  ms : Double,
  frame : Json,
  budget : Double,
) -> Unit {
  self.values.push(ms)
  if ms > budget {
    self.over += 1
  }
  if ms > self.worst_ms {
    self.worst_ms = ms
    self.worst_frame = frame
  }
}

///|
fn BudgetSamples::report(self : BudgetSamples) -> Json {
  let n = self.values.length()
  {
    "observations": Json(n),
    "overBudget": Json(self.over),
    "overBudgetPct": if n == 0 {
      Json::null()
    } else {
      Json(round2(100.0 * self.over.to_double() / n.to_double()))
    },
    "p95Ms": if n == 0 {
      Json::null()
    } else {
      Json(round2(@statistics.percentile(self.values, 0.95)))
    },
    "maxMs": if n == 0 {
      Json::null()
    } else {
      Json(round2(self.worst_ms))
    },
    "worstFrame": self.worst_frame,
  }
}

///|
fn summarize_frame_load(samples : Array[Json], fps : Double) -> Json {
  let budget = 1000.0 / fps
  let intervals = BudgetSamples::new()
  let engine = BudgetSamples::new()
  let mut worst_phases = Json::null()
  let mut skipped = 0
  let columns : Map[String, Array[Double]] = Map([])
  for i, sample in samples {
    guard sample is Object(fields) else { continue }
    for key, value in fields {
      if key.has_suffix("Ms") {
        let values = columns.get_or_init(key, () => [])
        if value is Number(ms, ..) {
          values.push(ms)
        }
      }
    }
    let frame = field(sample, "frame")
    let delta = number(field(sample, "frameDelta")).to_int()
    skipped += (delta - 1).max(0)
    // The first RAF interval starts midway through a frame. Gaps span multiple submissions.
    if i > 0 && delta == 1 {
      if field(sample, "rafMs") is Number(ms, ..) && ms >= 0 {
        intervals.observe(ms, frame, budget)
      }
    }
    match
      (
        field(sample, "updateMs"),
        field(sample, "drawCallbackMs"),
        field(sample, "renderCommandsMs"),
      ) {
      (Number(update, ..), Number(draw, ..), Number(render, ..)) if update >= 0 &&
        draw >= 0 &&
        render >= 0 => {
        let total = update + draw + render
        if total > engine.worst_ms {
          worst_phases = {
            "updateMs": Json(round2(update)),
            "drawCallbackMs": Json(round2(draw)),
            "renderCommandsMs": Json(round2(render)),
          }
        }
        engine.observe(total, frame, budget)
      }
      _ => ()
    }
  }
  let timings : Map[String, Json] = Map([])
  for key, values in columns {
    timings[key] = if values.is_empty() {
      Json::null()
    } else {
      summarize_numeric(values)
    }
  }
  {
    "timings": Json(timings),
    "frameLoad": {
      "targetFps": Json(fps),
      "budgetMs": Json(round2(budget)),
      "skippedSubmissions": Json(skipped),
      "interval": intervals.report(),
      "engineCpu": engine.report(),
      "worstEnginePhases": worst_phases,
    },
  }
}
