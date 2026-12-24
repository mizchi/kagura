///|
/// Every text of the rules, with where it is from.
fn all_texts() -> Array[String] {
  let texts : Array[String] = [..@sim.floor_names, ..@sim.difficulty_names]
  for kind in @sim.roster {
    texts.append([kind.name, kind.title, kind.spell.name, kind.spell.text])
    for quirk in kind.quirks {
      texts.push(quirk.text())
    }
  }
  for kind in @sim.traits {
    texts.append([kind.name(), kind.effect(1), kind.effect(2)])
  }
  for item in @sim.items {
    texts.append([item.name, item.text])
  }
  for relic in @sim.relics {
    texts.append([relic.name, relic.text])
  }
  for ability in @sim.abilities {
    texts.push(ability.name())
  }
  for
    place in (
      [Fight, Elite, Treasure, Camp, Event, Merchant, Boss] : Array[@sim.Place]) {
    texts.append([place.name(), place.text()])
  }
  for story in @sim.happenings {
    texts.append([story.name, story.text])
    for choice in story.choices {
      texts.append([choice.label, choice.good_text, choice.bad_text])
      for prize in [..choice.toll, ..choice.good, ..choice.bad] {
        texts.push(prize.text())
      }
    }
  }
  for seed in 0..<40 {
    for place in ([Fight, Elite, Boss] : Array[@sim.Place]) {
      for floor in 0..<@sim.floors {
        let foes = @sim.sample_encounter(seed, floor, place)
        texts.append([foes.name, foes.words])
      }
    }
  }
  texts
}

///|
test "the font has every character of the rules" {
  let missing : Array[(String, String)] = []
  for text in all_texts() {
    let lost = @kit.missing_glyphs(text)
    if lost != "" && !missing.contains((lost, text)) {
      missing.push((lost, text))
    }
  }
  assert_eq(missing, [])
}

///|
test "descriptions fit where they are shown" {
  for kind in @sim.roster {
    @testing.fits(kind.name, 160.0, lines=1)
    @testing.fits(kind.title, 226.0, lines=1)
    @testing.fits(kind.spell.name, 200.0, lines=1)
    @testing.fits(kind.spell.text, 226.0, lines=4)
  }
  for i, item in @sim.items {
    @testing.fits(item.name, 182.0, lines=1)
    // The cards of the spoils and the merchant have room for five.
    @testing.fits(item_effect(i), 182.0, lines=5)
  }
  for relic in @sim.relics {
    @testing.fits(relic.name, 182.0, lines=1)
    @testing.fits(relic.text, 182.0, lines=4)
    @testing.fits(relic.text, 216.0, lines=3)
  }
  for story in @sim.happenings {
    @testing.fits(story.text, 508.0, lines=5)
    for choice in story.choices {
      @testing.fits(choice.label, 360.0, lines=1)
      @testing.fits(choice.good_text, 508.0, lines=4)
      @testing.fits(choice.bad_text, 508.0, lines=4)
    }
  }
  for patron in patrons {
    @testing.fits(patron.2, 194.0, lines=4)
  }
}

///|
test "there is a picture for everyone and everything" {
  assert_eq(idle_places.length(), @sim.roster.length())
  assert_eq(strike_places.length(), @sim.roster.length())
  assert_eq(@sim.items.length(), gold_icon)
  assert_eq(relic_icon(@sim.relics.length()), trait_icon(Human))
  assert_eq(trait_icon(Bard) + 1, place_icon(Fight))
  assert_eq(icon_places.length(), logo_icon + 1)
  let inside = (
    place : (Int32, Int32, Int32, Int32, Int32, Int32),
    first : Int32,
  ) => {
    let (_, w, h) = page_files[first + place.0]
    place.1 + place.3 <= w && place.2 + place.4 <= h
  }
  for place in [..idle_places, ..strike_places, ..folk_places] {
    assert_true(inside(place, 0))
  }
  for place in icon_places {
    assert_true(inside(place, figure_pages))
  }
}
