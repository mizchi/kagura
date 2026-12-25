/**
 * One lively moment of each playkit game: the lines its script reads, and
 * optionally the saves to start from.
 *
 * The frame VRT and the Pages thumbnails both show it, so a change that stops a
 * game from being played this far fails there. `kagura play . help` lists the verbs; the
 * seed is 1. Keep a scene under half a minute of `wait` (1800 steps): the
 * thumbnails play it in real time. `kagura play --store file.json` writes a save.
 */
export const PLAYKIT_SCENES = {
  tower_defense: {
    script: [
      "click start", "click speed", "at 512 168", "at 224 168", "click call", "wait 700",
      "at 224 216", "click call", "wait 740", "click build_cannon", "at 512 216",
      "click call", "wait 540", "click build_frost", "at 272 216", "click call", "wait 165",
    ],
  },
  incremental: {
    // Four floors up, before the first dawn.
    store: {
      "kagura.incremental.night": "{\"version\":1,\"dust\":59723.012394179765,\"gathered\":445700.0123941741,\"netted\":1156.0933498879992,\"best\":0,\"share\":0,\"owned\":[23,15,7,0,6,5,4],\"voyage\":[1,503,1500],\"pace\":[0,3,5,10,13,19,28,36,49,64,91,110,162,231,290,353,414,480,545,612,744,896,1010,1247,1432,1669,2079,2458,2841,3611,4339,5167,5902,6669,7473,8731,10027,11995,13860,15960,17893,20609,23915,28299,31477,35989,39794,44516,48212,52053,56026,65148,70188,76853,87310,94470,114426,136151,149978,179210,229235,255416,284410,316831,359004,385240,421731],\"last_pace\":[],\"counts\":[4,2,0,1,2,1,40200,40200,1269,288,1058,6100,20049]}",
    },
    script: [
      "click start", "wait 200", "at 232 350", "wait 30", "at 255 295", "wait 30", "at 80 130", "wait 9",
    ],
  },
  farm: {
    // The fifth day's harvest.
    script: [
      "click start", "at 108 224", "at 148 224", "at 188 224", "at 188 264", "at 188 304", "at 148 304",
      "at 108 304", "at 108 264", "wait 88", "at 108 224", "at 148 224", "at 188 224", "at 188 264",
      "at 188 304", "at 148 304", "at 108 304", "at 108 264", "wait 90", "click home", "wait 45", "click next",
      "click ok", "at 108 224", "at 148 224", "at 188 224", "at 188 264", "at 188 304", "at 148 304",
      "at 108 304", "at 108 264", "wait 88", "at 508 304", "wait 70", "click sell", "click buy_turnip_5",
      "click buy_potato_1", "click buy_potato_1", "click buy_potato_1", "click close", "click hand_turnip",
      "at 108 224", "at 148 224", "at 188 224", "at 188 264", "at 188 304", "wait 115", "click hand_potato",
      "at 148 304", "at 108 304", "at 108 264", "wait 40", "at 108 224", "at 148 224", "at 188 224",
      "at 188 264", "at 188 304", "at 148 304", "at 108 304", "at 108 264", "wait 90", "click home", "wait 45",
      "click next", "click ok", "at 628 104", "wait 80", "click floor_1", "at 188 424", "wait 60", "at 268 424",
      "wait 60", "click home", "wait 180", "click next", "click ok", "at 108 224", "at 148 224", "at 188 224",
      "at 188 264", "at 188 304", "wait 55", "at 508 304", "wait 70", "click sell", "click tab_tools",
      "click buy_sprinkler", "click tab_seeds", "click buy_radish_5", "click buy_radish_5",
      "click buy_turnip_5", "click close", "click hand_sprinkler", "at 148 264", "wait 62", "click hand_turnip",
      "at 108 224", "at 148 224", "at 188 224", "at 188 264", "at 188 304", "wait 62", "at 228 224",
      "at 268 224", "at 308 224", "at 308 264", "at 308 304", "at 268 304", "at 228 304", "at 228 264",
      "wait 88", "click hand_radish", "at 228 224", "at 268 224", "at 308 224", "at 308 264", "at 308 304",
      "at 268 304", "at 228 304", "at 228 264", "wait 88", "at 228 224", "at 268 224", "at 308 224",
      "at 308 264", "at 308 304", "at 268 304", "at 228 304", "at 228 264", "wait 88", "click home", "wait 62",
      "click next", "click ok", "at 108 304", "at 148 304", "at 228 224", "at 268 224", "wait 34",
      "hover hand_strawberry", "wait 4",
    ],
  },
  pack_duel: {
    // A brace stops the fourth rival's big swing.
    script: [
      "click start", "click offer_0", "click cell_0_0", "click offer_1", "click cell_0_1", "click reroll",
      "click fight", "click speed", "wait 149", "click brace", "wait 147", "click next", "click offer_0",
      "click cell_2_0", "click offer_1", "click cell_2_1", "click reroll", "click fight", "wait 147",
      "click brace", "wait 195", "click next", "click offer_1", "click cell_0_2", "click offer_2",
      "click cell_1_2", "click reroll", "click fight", "wait 157", "click brace", "wait 210", "click brace",
      "wait 217", "click next", "click widen", "click offer_0", "click cell_3_1", "click reroll", "click fight",
      "wait 147", "click brace", "wait 27",
    ],
  },
  factory: {
    // The third order, with two assemblers and four furnaces running. It builds
    // while paused, so the time between two clicks does not matter.
    script: [
      "click start", "drag c_16_3 c_2_5", "click fast", "wait 185", "key space",
      "click build_miner", "click c_16_2", "drag c_16_2 c_15_2", "drag c_15_2 c_15_3", "key space", "wait 500",
      "click accept", "key space", "click c_11_3", "drag c_13_3 c_13_4", "drag c_13_4 c_9_4", "drag c_9_4 c_9_3",
      "click build_furnace", "click c_11_4", "drag c_13_3 c_13_2", "drag c_13_2 c_9_2", "drag c_9_2 c_9_3",
      "click build_furnace", "click c_11_2", "key space", "wait 400", "key space",
      "click build_miner", "click c_16_8", "drag c_16_8 c_5_8", "drag c_5_8 c_5_3", "key space", "wait 200", "key space",
      "click build_furnace", "click c_11_8", "key space", "wait 480", "click accept", "key space",
      "click c_5_3", "click build_assembler", "click c_7_5", "drag c_7_3 c_7_5", "drag c_7_8 c_7_5", "drag c_7_5 c_2_5",
      "click build_miner", "click c_16_9", "drag c_16_9 c_15_9", "drag c_15_9 c_15_8",
      "click c_7_5", "key space", "wait 180",
    ],
  },
  autochess: {
    // The fourth battle, fire mages against the front row.
    script: [
      "click start", "click shop_0", "click cell_3_1", "click shop_3", "click cell_3_2", "click shop_1",
      "click cell_3_0", "click shop_2", "click fight", "click speed", "click speed", "wait 240",
      "click proceed", "wait 1", "click news", "click shop_1", "click shop_3", "click cell_0_3", "click shop_4",
      "click fight", "wait 340", "click proceed", "wait 1", "click news", "click shop_1", "click shop_2",
      "click fight", "wait 290", "click speed", "wait 440", "click proceed", "wait 1", "click news",
      "click slot", "click slot", "click shop_2", "click cell_0_0", "drag bench_2 cell_1_2", "click fight",
      "wait 112",
    ],
  },
  twentyfold: {
    // The last battle of a run, against the dragon in its forge.
    store: {
      "kagura.twentyfold.run": "{\"seed\":3,\"difficulty\":1,\"draws\":74,\"stage\":[\"Prepare\",{\"name\":\"炉の赤竜\",\"words\":\"息吹は狙われた者の列をまるごと焼く。一列に並ばないこと\",\"place\":\"Boss\",\"posts\":[{\"kind\":54,\"stars\":1,\"cell\":21,\"items\":[]},{\"kind\":49,\"stars\":2,\"cell\":28,\"items\":[]},{\"kind\":45,\"stars\":2,\"cell\":20,\"items\":[]},{\"kind\":44,\"stars\":1,\"cell\":31,\"items\":[]},{\"kind\":44,\"stars\":1,\"cell\":15,\"items\":[]},{\"kind\":47,\"stars\":1,\"cell\":4,\"items\":[]}],\"health\":182,\"damage\":67}],\"floor\":2,\"nodes\":[{\"place\":\"Fight\",\"row\":0,\"lane\":0,\"next\":[3]},{\"place\":\"Fight\",\"row\":0,\"lane\":1,\"next\":[3,4]},{\"place\":\"Fight\",\"row\":0,\"lane\":3,\"next\":[4]},{\"place\":\"Event\",\"row\":1,\"lane\":1,\"next\":[5]},{\"place\":\"Fight\",\"row\":1,\"lane\":2,\"next\":[6,7]},{\"place\":\"Fight\",\"row\":2,\"lane\":0,\"next\":[8,9]},{\"place\":\"Fight\",\"row\":2,\"lane\":1,\"next\":[10]},{\"place\":\"Event\",\"row\":2,\"lane\":3,\"next\":[10]},{\"place\":\"Treasure\",\"row\":3,\"lane\":0,\"next\":[11]},{\"place\":\"Merchant\",\"row\":3,\"lane\":1,\"next\":[11]},{\"place\":\"Event\",\"row\":3,\"lane\":2,\"next\":[12]},{\"place\":\"Fight\",\"row\":4,\"lane\":0,\"next\":[13]},{\"place\":\"Event\",\"row\":4,\"lane\":1,\"next\":[14]},{\"place\":\"Elite\",\"row\":5,\"lane\":0,\"next\":[15]},{\"place\":\"Elite\",\"row\":5,\"lane\":2,\"next\":[15,16]},{\"place\":\"Camp\",\"row\":6,\"lane\":1,\"next\":[17]},{\"place\":\"Camp\",\"row\":6,\"lane\":2,\"next\":[17]},{\"place\":\"Boss\",\"row\":7,\"lane\":1,\"next\":[]}],\"at\":17,\"trail\":[0,3,5,8,11,13,15,17],\"fate\":29,\"gold\":1,\"rank\":8,\"xp\":4,\"inspiration\":0,\"heart\":18,\"next_id\":43,\"party\":[{\"id\":1,\"kind\":1,\"stars\":2,\"cell\":19,\"seat\":-1,\"items\":[]},{\"id\":2,\"kind\":5,\"stars\":2,\"cell\":16,\"seat\":-1,\"items\":[1,20]},{\"id\":5,\"kind\":9,\"stars\":2,\"cell\":8,\"seat\":-1,\"items\":[10]},{\"id\":8,\"kind\":14,\"stars\":2,\"cell\":11,\"seat\":-1,\"items\":[5]},{\"id\":10,\"kind\":13,\"stars\":1,\"cell\":27,\"seat\":-1,\"items\":[]},{\"id\":13,\"kind\":22,\"stars\":2,\"cell\":24,\"seat\":-1,\"items\":[22,12,1]},{\"id\":14,\"kind\":15,\"stars\":2,\"cell\":3,\"seat\":-1,\"items\":[6,14,3]},{\"id\":19,\"kind\":9,\"stars\":2,\"cell\":-1,\"seat\":2,\"items\":[]},{\"id\":29,\"kind\":15,\"stars\":2,\"cell\":-1,\"seat\":1,\"items\":[]},{\"id\":31,\"kind\":18,\"stars\":2,\"cell\":35,\"seat\":-1,\"items\":[15,10,1]},{\"id\":35,\"kind\":5,\"stars\":1,\"cell\":-1,\"seat\":0,\"items\":[]},{\"id\":36,\"kind\":5,\"stars\":1,\"cell\":-1,\"seat\":4,\"items\":[]},{\"id\":42,\"kind\":21,\"stars\":1,\"cell\":0,\"seat\":-1,\"items\":[]}],\"bag\":[],\"relics\":[14,3,13,11,20],\"shop\":[24,24,20,8,23],\"held\":false,\"free_rolls\":0,\"wins\":11,\"losses\":1,\"felled\":70,\"last_foe\":\"炉の赤竜\",\"news\":[[\"Raised\",2],[\"RankedUp\",4],[\"RankedUp\",5],[\"Raised\",5],[\"Forged\",22],[\"Forged\",12],[\"RankedUp\",6],[\"Raised\",1],[\"Raised\",14],[\"Forged\",6],[\"RankedUp\",7],[\"Raised\",8],[\"Forged\",14],[\"Raised\",19],[\"Raised\",31],[\"Raised\",29],[\"Forged\",15],[\"RankedUp\",8],[\"Raised\",13]]}",
    },
    script: ["click resume", "click fight", "wait 420"],
  },
  tactics: {
    // The third map's fourth turn, choosing an attack across the river.
    script: [
      "click map3", "click first", "wait 60", "click speed", "click cell_18", "click cell_37", "click wait",
      "click cell_46", "click cell_49", "click wait", "click cell_17", "click cell_62", "click wait",
      "click cell_48", "click cell_79", "click wait", "click cell_34", "click cell_50", "click wait",
      "click cell_31", "click cell_34", "click wait", "click cell_33", "click build_rocketeer", "click end",
      "wait 204", "click cell_37", "click cell_39", "click attack", "wait 30", "click cell_62",
      "click cell_107", "click capture", "wait 30", "click cell_79", "click cell_80", "click capture",
      "wait 30", "click cell_50", "click cell_67", "click capture", "wait 30", "click cell_33", "click cell_64",
      "click wait", "click cell_34", "click cell_65", "click wait", "click cell_49", "click cell_21",
      "click wait", "click cell_33", "click build_rocketeer", "click end", "wait 247", "click cell_64",
      "click cell_66", "click attack", "wait 30", "click cell_107", "click cell_107", "click capture",
      "wait 30", "click cell_67", "click cell_67", "click capture", "wait 30", "click cell_21", "click cell_21",
      "click attack", "wait 30", "click cell_80", "click cell_80", "click capture", "wait 30", "click cell_33",
      "click cell_50", "click wait", "click cell_39", "click cell_25", "click attack", "wait 30",
      "click cell_65", "click cell_96", "click attack", "wait 30", "click cell_33", "click build_infantry",
      "click end", "wait 256", "click cell_33", "click cell_35", "click attack", "wait 30", "click cell_96",
      "click cell_96", "click attack", "wait 30", "click cell_80", "click cell_80", "click capture", "wait 30",
      "click cell_21", "click cell_21", "click attack", "wait 30", "click cell_50", "click cell_81",
      "click wait", "click cell_66", "click cell_38", "wait 45",
    ],
  },
  ship: {
    // The engine room burns while a volley is in the air.
    script: [
      "click start", "click speed", "click foe_magazine", "wait 72", "click fire", "wait 118", "click fire",
      "wait 118", "click fire", "wait 118", "click fire", "wait 126", "click deal_0", "click sail",
      "click ready", "click foe_magazine", "wait 114", "click fire", "wait 188", "click fire", "wait 188",
      "click fire", "wait 188", "click fire", "wait 126", "click deal_1", "click way_2", "click sail",
      "click deal_0", "click sail", "click ready", "click sailor_2", "click room_sickbay", "click foe_shield",
      "wait 330", "click pause", "click sailor_2", "click room_engine", "click foe_magazine", "click speed",
      "click fire", "wait 26",
    ],
  },
  roguelike: {
    // Three goblins on the second floor, one being inspected.
    script: [
      "click start", "wait 20", "key space", "wait 23", "key space", "wait 95", "key c", "key down",
      "key space", "wait 211", "key space", "wait 47", "key c", "key right", "key f", "key z", "key z",
      "key space", "wait 43", "key down", "key down", "key down", "key down", "key down", "key down",
      "key space", "wait 47", "key z", "key z", "key z", "key z", "key space", "wait 159", "key f", "key f",
      "key f", "key f", "key f", "key z", "key 1", "key space", "wait 31", "key t", "key v", "wait 143",
      "key v", "key space", "wait 47", "key f", "key down", "key down", "key down", "key 3", "key enter",
      "key space", "wait 59", "key f", "key f", "key f", "key f", "key c", "key c", "key f", "key f", "key f",
      "key f", "key f", "key c", "key c", "key space", "wait 219", "key left", "key f", "key down", "key down",
      "key left", "key z", "key z", "key space", "wait 35", "key space", "wait 243", "key down", "key space",
      "key z", "wait 60", "hover foe204", "wait 10",
    ],
  },
};
