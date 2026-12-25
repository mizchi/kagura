package physics_common

// Seconds at rest before a body may sleep.
@(private)
SLEEP_TIME_THRESHOLD :: 0.5

// Bodies joined by contacts, as a union-find forest over body indices.
Island_Node :: struct {
	parent, rank: i32,
	can_sleep:    bool, // meaningful on a root
}

// Bodies sleep and wake as whole islands: an island sleeps once every dynamic body in it
// has been at rest long enough, and one that has not keeps the rest awake.
//
// `islands` is scratch. Each contact has the indices of its two bodies as `a` and `b`.
update_sleep :: proc(
	bodies: []$Body,
	contacts: []$Contact,
	islands: ^[dynamic]Island_Node,
	dt: f64,
	$is_at_rest: proc(body: ^Body) -> bool,
) {
	any_asleep, any_candidate: bool
	for &body in bodies {
		if body.type != .Dynamic {
			continue
		}
		any_asleep ||= body.is_sleeping
		if is_at_rest(&body) {
			body.sleep_timer += dt
			any_candidate ||= body.sleep_timer >= SLEEP_TIME_THRESHOLD
		} else {
			wake(&body)
		}
	}
	// Nothing to put to sleep and nothing to wake, whatever the islands are.
	if !any_asleep && !any_candidate {
		return
	}

	resize(islands, len(bodies))
	for &node, i in islands {
		node = {i32(i), 0, true}
	}
	for &c in contacts {
		island_union(islands[:], c.a, c.b)
	}
	for &body, i in bodies {
		if body.type == .Dynamic && !(body.sleep_timer >= SLEEP_TIME_THRESHOLD) {
			islands[island_find(islands[:], i32(i))].can_sleep = false
		}
	}
	for &body, i in bodies {
		if body.type != .Dynamic {
			continue
		}
		if !islands[island_find(islands[:], i32(i))].can_sleep {
			if body.is_sleeping {
				wake(&body)
			}
		} else if !body.is_sleeping {
			body.is_sleeping = true
			body.velocity = {}
			body.angular_velocity = {}
		}
	}
}

wake :: proc(body: ^$Body) {
	body.is_sleeping = false
	body.sleep_timer = 0.0
}

@(private)
island_find :: proc(nodes: []Island_Node, i: i32) -> i32 {
	x := i
	for nodes[x].parent != x {
		nodes[x].parent = nodes[nodes[x].parent].parent
		x = nodes[x].parent
	}
	return x
}

@(private)
island_union :: proc(nodes: []Island_Node, a, b: i32) {
	ra, rb := island_find(nodes, a), island_find(nodes, b)
	if ra == rb {
		return
	}
	if nodes[ra].rank < nodes[rb].rank {
		ra, rb = rb, ra
	}
	nodes[rb].parent = ra
	if nodes[ra].rank == nodes[rb].rank {
		nodes[ra].rank += 1
	}
}
