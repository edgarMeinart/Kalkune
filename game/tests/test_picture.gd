extends RefCounted
## The size of the 3D picture (game/environment/picture_size.gd): it follows the graphics card and not the processor.

var t: Object


## Plays `seconds` with the display at 60 Hz: the card needs `card` ms for the whole canvas, the page `page` ms. `tells`: 1 = the browser gives
## the time of the card, 0 = it has no answer, -1 = it cannot. Gives the size at the end.
func _play(size: PictureSize, seconds: float, card: float, page: float, tells := 1) -> float:
	var end := seconds
	while end > 0.0:
		var need := card * size.scale * size.scale
		var frame := maxf(1000.0 / 60.0, maxf(need, page)) / 1000.0
		size.step(frame, 1.0, true, func() -> Array: return [need if tells > 0 else float(tells), page])
		end -= frame
	return size.scale


func test_a_slow_card_makes_the_picture_smaller_and_it_comes_back() -> bool:
	for tells: int in [1, 0, -1]:
		var size := PictureSize.new()
		t.equal(_play(size, 10.0, 8.0, 8.0, tells), 1.0, "a fast card, %d" % tells)
		var slow := _play(size, 60.0, 25.0, 8.0, tells)
		t.check(slow < 0.9 and 25.0 * slow * slow < PictureSize.LATE, "a slow card, %d: %.2f" % [tells, slow])
		t.equal(_play(size, 120.0, 8.0, 8.0, tells), 1.0, "the card has time again, %d" % tells)
		t.equal(_play(size, 60.0, 200.0, 8.0, tells), PictureSize.LEAST, "a very slow card, %d" % tells)
	return true


func test_a_slow_processor_does_not() -> bool:
	for tells: int in [1, 0, -1]:
		var size := PictureSize.new()
		t.equal(_play(size, 60.0, 12.0, 50.0, tells), 1.0, "only the processor is slow, %d" % tells)
	return true


## The log says why the frames are slow: a trial that does not help means that not the pixels are the reason.
func test_the_log_tells_the_trials() -> bool:
	var size := PictureSize.new()
	_play(size, 60.0, 12.0, 25.0, -1)
	t.equal(size.told(), "work=25.0 card=0.0 smaller=0/1", "only the processor is slow")
	t.equal(size.told(), "work=0.0 card=0.0 smaller=0/0", "each line counts anew")
	for i in 20:
		size.step(1.0, 1.0, false, func() -> Array: return [0.0, 900.0])
	t.equal(size.told(), "work=0.0 card=0.0 smaller=0/0", "the loading is no play")
	_play(size, 120.0, 25.0, 8.0, -1)
	t.check(size.told().begins_with("work=8.0 card=0.0 smaller=1/"), "only the card is slow")
	return true


func test_when_both_are_slow_the_slower_one_counts() -> bool:
	for tells: int in [1, -1]:
		var size := PictureSize.new()
		t.equal(_play(size, 60.0, 25.0, 50.0, tells), 1.0, "the page holds the frames, a smaller picture helps nobody, %d" % tells)
		size = PictureSize.new()
		var both := _play(size, 60.0, 80.0, 35.0, tells)
		t.check(both < 0.85, "the card holds them, %d: %.2f" % [tells, both])
	return true


## The browser knows the time of the card and the page is quick: the frames are late because of the graphics process or another program.
func test_late_frames_with_a_quick_card_change_nothing() -> bool:
	var size := PictureSize.new()
	for i in 1000:
		size.step(0.04, 1.0, true, func() -> Array: return [6.0, 6.0])
	t.equal(size.scale, 1.0, "40 ms between two frames")
	return true


func test_a_gap_in_the_answers_changes_nothing() -> bool:
	var size := PictureSize.new()
	_play(size, 5.0, 8.0, 50.0)
	for i in 50:
		size.step(0.05, 1.0, true, func() -> Array: return [0.0, 6.0])
	t.equal(size.scale, 1.0, "the clock of the card jumped for 2.5 s")
	return true


# ---------------------------------------------------------------- without a page: card_time.gd

## Plays `seconds` without a page, with the display at 60 Hz: the engine measures `told` ms for a picture that needs `card` ms on the whole canvas
## (`told` < 0: the same as `card`), the game works `own` ms. Gives the size at the end.
func _play_app(size: PictureSize, time: CardTime, seconds: float, card: float, own: float, told := -1.0) -> float:
	var end := seconds
	while end > 0.0:
		var need := card * size.scale * size.scale
		var frame := maxf(1000.0 / 60.0, maxf(need, own))
		time.step(need if told < 0.0 else told, own, frame)
		size.step(frame / 1000.0, 1.0, true, func() -> Array: return [time.ms(), time.page()])
		end -= frame / 1000.0
	return size.scale


func test_the_app_has_the_numbers_of_the_page() -> bool:
	var found := RegEx.create_from_string("NEW = ([\\d.]+), MOST = ([\\d.]+)").search(FileAccess.get_file_as_string("res://../web/src/cardTime.js"))
	t.check(found != null, "cardTime.js has its numbers")
	if found:
		t.equal(CardTime.NEW, found.get_string(1).to_float(), "the part of a new answer")
		t.equal(CardTime.MOST, found.get_string(2).to_float(), "the longest frame that counts")
	return true


## The same cases as web/test/cardTime.test.mjs.
func test_the_time_of_the_card_is_smooth_and_only_a_new_answer_counts() -> bool:
	var time := CardTime.new()
	time.step(0.0, 5.0, 16.0)
	t.equal(time.ms(), 0.0, "no answer yet")
	time.step(10.0, 5.0, 16.0)
	t.equal(time.ms(), 10.0, "the first answer")
	t.equal(time.ms(), 0.0, "it counts once")
	time.step(20.0, 5.0, 16.0)
	t.check(is_equal_approx(time.ms(), 12.0), "a new answer is a fifth")
	time.step(900.0, 5.0, 900.0)
	t.check(is_equal_approx(time.ms(), 12.0 + 0.2 * (100.0 - 12.0)), "one very long frame counts as 100 ms")
	t.check(time.page() > 0.0 and time.page() < 5.0, "the work of the game is smooth too: %.2f" % time.page())
	return true


func test_an_engine_that_does_not_tell_and_one_that_tells_wrong() -> bool:
	var time := CardTime.new()
	time.step(8.0, 5.0, 16.0)
	for i in CardTime.SILENT - 1:
		time.step(0.0, 5.0, 16.0)
	t.equal(time.ms(), 8.0, "a gap in the answers is no end of them")
	time.step(0.0, 5.0, 16.0)
	t.equal(time.ms(), -1.0, "OpenGL ES: no time stamps of the card")
	time.step(8.0, 5.0, 16.0)
	t.equal(time.ms(), 8.0, "the answers are there again")
	time = CardTime.new()
	for i in 60:
		time.step(90.0, 5.0, 16.7)
	t.equal(time.ms(), -1.0, "90 ms in a frame of 16.7 ms cannot be")
	return true


func test_the_app_follows_the_card_and_not_the_processor() -> bool:
	var size := PictureSize.new()
	var time := CardTime.new()
	t.equal(_play_app(size, time, 10.0, 8.0, 8.0), 1.0, "a fast card")
	var slow := _play_app(size, time, 60.0, 25.0, 8.0)
	t.check(slow < 0.9 and 25.0 * slow * slow < PictureSize.LATE, "a slow card: %.2f" % slow)
	t.equal(_play_app(size, time, 120.0, 8.0, 8.0), 1.0, "the card has time again")
	t.equal(_play_app(PictureSize.new(), CardTime.new(), 60.0, 12.0, 50.0), 1.0, "only the processor is slow")
	t.equal(_play_app(PictureSize.new(), CardTime.new(), 60.0, 25.0, 50.0), 1.0, "the game holds the frames, a smaller picture helps nobody")
	# an engine without an answer, and one with a wrong answer: the trial finds the cause (as Chrome on a Mac)
	for told: float in [0.0, 90.0]:
		var blind := _play_app(PictureSize.new(), CardTime.new(), 120.0, 25.0, 8.0, told)
		t.check(blind < 0.9, "a slow card that tells %.0f ms: %.2f" % [told, blind])
		t.equal(_play_app(PictureSize.new(), CardTime.new(), 120.0, 8.0, 8.0, told), 1.0, "a fast card that tells %.0f ms" % told)
	return true


func test_the_size_stays_in_a_menu_and_keeps_the_option() -> bool:
	var size := PictureSize.new()
	for i in 600:
		size.step(0.05, 1.0, false, func() -> Array: return [40.0, 5.0])
	t.equal(size.scale, 1.0, "a menu is open")
	size.step(0.02, 0.5, true, func() -> Array: return [5.0, 5.0])
	t.equal(size.scale, 0.5, "the option is 50 %")
	return true


# The frames of a MacBook (M1 Pro, Chrome) with 96 and 128 dead in the view, in 1/60 s, with the size 1.0 and 0.7. The browser tells no time of the card there.
const DEAD_96 := ["121112111211211121121112112111211121211112111121112111211121121112111212111121121112111211121112111211121121112121112111", "111111111112111111111111111111111111111121111111111111111121111111111111211111111111111111121111111112111112111111111112"]
const DEAD_128 := ["121112111111211121121121121121212121221212121212121121211212112212121211212112121121211212112111211211211122111212111211", "211211211121121121111212112111121112112112111121112112111211212111211212111212111212112111121121121112111212111211212111"]


## Plays `seconds` with the frames of `rows`; a size between the two has frames of both. Gives [the size at the end, how often it changed, the smallest size].
func _replay(size: PictureSize, seconds: float, rows: Array) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = 4
	var was := size.scale
	var changes := 0
	var least := was
	var i := 0
	var time := 0.0
	while time < seconds:
		var row: String = rows[int(random.randf() < (1.0 - size.scale) / 0.3)]
		var frame := int(row[i % row.length()]) / 60.0
		size.step(frame, 1.0, true, func() -> Array: return [-1.0, frame * 970.0])      # the waits for the card are in the work of the page
		changes += int(size.scale != was)
		was = size.scale
		least = minf(least, was)
		time += frame
		i += 1
	return [was, changes, least]


func test_late_frames_of_an_unknown_card_make_the_picture_smaller_only_if_it_helps() -> bool:
	var size := PictureSize.new()
	var card := _replay(size, 60.0, DEAD_96)
	t.check(card[0] <= 0.85, "96 dead: the card is a large part of it: %s" % [card])
	var stays := _replay(size, 300.0, DEAD_96)
	t.check(stays[1] <= 12, "and the size does not pump: %s" % [stays])
	t.equal(_replay(size, 120.0, ["1", "1"])[0], 1.0, "without the dead the whole size comes back")
	var other := _replay(PictureSize.new(), 570.0, DEAD_128)      # 20 s, then pauses of 1, 2 and 4 minutes
	t.check(other[0] == 1.0 and other[1] <= 8, "128 dead: the processor is the cause, a smaller picture does not stay: %s" % [other])
	return true


func test_a_fight_that_gets_worse_in_a_trial_gives_the_size_back() -> bool:
	var size := PictureSize.new()
	_replay(size, 20.0, ["1", "1"])
	var time := 0.0
	while size.scale == 1.0 and time < 20.0:      # until the trial begins
		_replay(size, 0.1, DEAD_96)
		time += 0.1
	t.check(size.scale < 1.0, "a trial begins")
	_replay(size, 8.0, [DEAD_128[0], DEAD_128[0]])
	t.equal(size.scale, 1.0, "more dead came in it: it did not help")
	return true


func test_no_trial_while_something_loads() -> bool:
	var size := PictureSize.new()
	for i in 6000:
		var frame := int(DEAD_96[0][i % DEAD_96[0].length()]) / 60.0
		size.step(frame, 1.0, true, func() -> Array: return [-1.0, frame * 970.0, true])
	t.equal(size.scale, 1.0, "tiles load")
	return true


# ---------------------------------------------------------------- simulated players

## Plays `seconds` from the size `from`. `need(time)` = [ms of the processor, ms for the pixels of the whole canvas]; `hz` of the display, 0 = it holds
## no frame; `long` = the part of the frames that are 20 to 60 ms longer by chance; `mixed` = a full queue: frames of 5 ms, then a long one.
## No browser tells the time of the card here. Gives for each 20 s [the size, the frames in a second], and how often the size changed.
func _player(seconds: float, from: float, hz: int, need: Callable, long := 0.03, mixed := false) -> Array:
	var size := PictureSize.new()
	size.scale = from
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var rows := []
	var changes := 0
	var time := 0.0
	var debt := 0.0
	var frames := 0
	while time < seconds:
		var cost: Array = need.call(time)
		var ms: float = (cost[0] + cost[1] * size.scale * size.scale) * random.randf_range(0.95, 1.05)
		if mixed:
			debt += ms - 5.0
			ms = 5.0
			if random.randf() < 0.3:
				ms += maxf(0.0, debt)
				debt = 0.0
		if random.randf() < long:
			ms += random.randf_range(20.0, 60.0)
		if hz:
			ms = ceilf(ms * hz / 1000.0 - 0.06) * 1000.0 / hz
		var was := size.scale
		size.step(ms / 1000.0, 1.0, true, func() -> Array: return [-1.0, ms, false])
		changes += int(size.scale != was)
		time += ms / 1000.0
		frames += 1
		if time >= 20.0 * (rows.size() + 1):
			rows.append([size.scale, frames / 20.0])
			frames = 0
	return [rows, changes]


## A MacBook that stood at 60 % with 10 ms for a frame, because some long frames held it there.
func test_the_free_time_belongs_to_the_picture() -> bool:
	for hz: int in [0, 60, 120]:
		var got := _player(180.0, 0.6, hz, func(_time: float) -> Array: return [4.0, 16.7])
		for row: Array in got[0].slice(2):
			t.check(row[0] >= 0.75 and row[1] > 50.0, "display %d: %s" % [hz, got])
		t.check(got[1] <= 16, "and it does not swing: %d changes" % got[1])
	return true


func test_a_full_queue_of_quick_and_long_frames_is_a_slow_picture() -> bool:
	var got := _player(180.0, 1.0, 0, func(_time: float) -> Array: return [4.0, 24.0], 0.02, true)
	for row: Array in got[0].slice(2):
		t.check(row[0] <= 0.8 and row[1] > 50.0, "Firefox: %s" % [got])
	return true


func test_the_size_follows_the_place() -> bool:
	for hz: int in [0, 60]:
		var got := _player(240.0, 1.0, hz, func(time: float) -> Array: return [4.0, 8.0] if time > 60.0 and time < 120.0 else [5.0, 22.0], 0.02)
		var rows: Array = got[0]
		t.check(rows[2][0] <= 0.8 and rows[2][1] > 48.0, "display %d, the yard: %s" % [hz, got])
		t.equal(rows[5][0], 1.0, "display %d, the open country: %s" % [hz, got])
		t.check(rows[8][0] <= 0.8 and rows[8][1] > 48.0, "display %d, the yard again: %s" % [hz, got])
	return true


func test_a_fight_that_costs_the_processor_changes_nothing() -> bool:
	var got := _player(240.0, 1.0, 60, func(time: float) -> Array: return [22.0, 9.0] if time > 60.0 and time < 120.0 else [5.0, 9.0])
	for row: Array in got[0]:
		t.equal(row[0], 1.0, "the size stays: %s" % [got])
	return true
