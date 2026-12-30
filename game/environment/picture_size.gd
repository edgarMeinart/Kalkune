class_name PictureSize
extends RefCounted
## The part 0..1 of the canvas that the 3D picture has. The free time of a frame belongs to the picture: it gets larger while 60 frames in a second stay,
## and smaller when they do not and the graphics card is the cause. A smaller picture does not help a slow processor. The page tells what the card needs
## for a frame, where the browser gives it, and what the page itself works in one (web/src/cardTime.js).
## Chrome on a Mac and Firefox do not tell the time of the card, and the work of the page has its waits for the card in it. There a trial finds the cause:
## the picture gets smaller for some seconds, and stays so only if the frames get shorter by a good part of what the pixels can give.
## All is measured in the mean time of the frames of `WINDOW` s, without the long ones if they are few: a long frame now and then (a tile, the memory) says nothing of
## the size. The mean and not the median: with a full queue a browser gives frames of 5 and of 70 ms in turn.

const LEAST := 0.6
const STEP := 0.05
const LEAP := 0.3              ## a trial makes the picture so much smaller: a display of 60 Hz shows no gain between 17 and 33 ms
const WINDOW := 3.0            ## s of frames, all of them after the last change
const FEWEST := 8              ## frames in it
const RARE := 0.06             ## so large a part of the frames may be long ones that do not count: more of them are no accident
const LONG := 2.2              ## times the median
const GOAL := 14.5             ## ms of a frame: 60 in a second with some time left
const HELD := 16.95            ## a frame that waits for a display of 60 Hz is not longer
const HOLDS := 17.3            ## ms: a larger size that needs more does not stay
const LATE := 18.0             ## ms: 60 in a second are lost
const CARD := 14.0             ## ms of the card that leave some time in a frame of 1/60 s
const CARD_OVER := 15.4
const SILENT := 3.0            ## s without an answer of the card: then its time is unknown
const ASK := 0.1               ## s between two questions: each one is a call to the page
const LOOK := 0.5              ## s between two decisions
const LASTS := 7               ## looks in a row with late frames before the picture gets smaller: two windows, for some seconds have more long frames by chance
const FAR := 25.0              ## ms: with such a mean the half of them is enough
const SETTLE := 0.5            ## s after a change that do not count
const CALM := 20.0             ## s of play before the first trial: the entry has long frames of its own
const PROBE := 4.0             ## s at a size before a larger one, when the display hides how much time is free
const HELPS := 0.3             ## the part of the gain that a trial must bring; 1 = all of the frame is the work for the pixels
const LEAST_GAIN := 0.5        ## ms
const REST := 60.0             ## s after a trial that did not help; twice as long after each one more
const WORSE := 1.4             ## a frame so many times as long as at the last trial that did not help: a new trial need not wait
const BLOCK := 20.0            ## s after a larger size that did not hold; twice as long after each one more
const MOST_REST := 240.0
const MOST_BLOCK := 80.0

enum { NONE, SMALLER, LARGER }

var scale := 1.0
var _frames: Array[float] = []      ## ms
var _sum := 0.0
var _settle := 0.0
var _look := 0.0
var _next := 0.0
var _heard := INF              ## s since the last answer of the card
var _card := 0.0
var _page := 0.0
var _lates := 0                ## looks in a row
var _free := 0                 ## … with a card that can do more
var _trial := NONE
var _before := 1.0             ## the size and the mean time before the change that is on trial
var _before_ms := 0.0
var _slope := -1.0             ## ms for the pixels of the whole canvas, as the last change showed; -1 = not known
var _rest := 0.0
var _rests := REST
var _failed_ms := INF
var _block := 0.0
var _blocks := BLOCK
var _since := 0.0              ## s at this size
var _played := 0.0
var _asked := 0                ## for `told`: how often the page answered, the sums of its answers, and the trials of a smaller picture
var _works := 0.0
var _cards := 0.0
var _tried := 0
var _helped := 0


## A frame of `delta` s. `most` = the largest size, `playing` = false: the size stays. `ask` gives [the ms of the card, the ms of the page]; the card:
## 0 = nothing new, -1 = unknown; and true while something loads.
func step(delta: float, most: float, playing: bool, ask: Callable) -> void:
	scale = clampf(scale, minf(LEAST, most), most)
	_next -= delta
	_heard += delta
	if _next <= 0.0:
		_next = ASK
		var told: Array = ask.call()
		_page = told[1]
		if playing:      # the loading and the menu are no play
			_asked += 1
			_works += _page
			_cards += told[0] if told[0] > 0.0 else _card if _heard < SILENT else 0.0
		if told.size() > 2 and told[2]:      # a tile or a program loads: these frames say nothing of the size
			_stop()
		if told[0] > 0.0:
			_card = told[0]
			_heard = 0.0
	if not playing:
		_stop()
		return
	_played += delta
	_since += delta
	_rest -= delta
	_block -= delta
	_settle -= delta
	if _settle > 0.0:
		return
	_frames.append(delta * 1000.0)
	_sum += delta * 1000.0
	while _sum - _frames[0] >= WINDOW * 1000.0:
		_sum -= _frames.pop_front()
	_look -= delta
	if _look > 0.0 or _sum < WINDOW * 1000.0 or _frames.size() < FEWEST:
		return
	_look = LOOK
	_decide(_mean(), most)


## "work=8.1 card=5.2 smaller=1/2" since the last call: the mean ms of the page and of the card (0 = unknown) for a frame, and how many trials of
## a smaller picture helped. 0/1 at 50 frames in a second = not the pixels are slow.
func told() -> String:
	var out := "work=%.1f card=%.1f smaller=%d/%d" % [_works / maxi(_asked, 1), _cards / maxi(_asked, 1), _helped, _tried]
	_asked = 0
	_works = 0.0
	_cards = 0.0
	_tried = 0
	_helped = 0
	return out


## The last frames do not count.
func forget() -> void:
	_frames.clear()
	_sum = 0.0
	_lates = 0
	_free = 0


func _mean() -> float:
	var sorted := _frames.duplicate()
	sorted.sort()
	var most := maxf(LATE, LONG * sorted[sorted.size() / 2])
	var n := sorted.size()
	while n > 0 and sorted[n - 1] > most:
		n -= 1
	if sorted.size() - n > ceili(RARE * sorted.size()):
		n = sorted.size()
	var sum := 0.0
	for i in n:
		sum += sorted[i]
	return sum / n


func _decide(ms: float, most: float) -> void:
	var known := _heard < SILENT
	var card_is_it := known and _card > maxf(CARD_OVER, _page)
	if _trial != NONE:
		_end_trial(ms, known, card_is_it)
		if _trial == NONE and _frames.is_empty():      # the size before it came back
			return
	_lates = _lates + 1 if ms > LATE and (card_is_it or not known) else 0
	if _lates >= (LASTS if ms < FAR else LASTS / 2) and scale > LEAST:
		if known:
			_change(maxf(LEAST, scale - STEP))
		elif (_rest <= 0.0 or ms > WORSE * _failed_ms) and _played >= CALM:
			_try(SMALLER, maxf(LEAST, scale - LEAP), ms)
		return
	if scale >= most or ms > LATE and not known:
		return
	var larger := minf(most, scale + STEP)
	if known:
		_free = _free + 1 if _card * _pixels(larger) < CARD else 0      # at most as much more as there are more pixels
		if _free >= 4 and _block <= 0.0:
			_try(LARGER, larger, ms)
	elif ms * _pixels(larger) <= GOAL:      # this holds whatever the pixels cost
		_try(LARGER, larger, ms)
	elif _block <= 0.0 and (_slope >= 0.0 and ms + _slope * (larger * larger - scale * scale) <= GOAL or ms > GOAL + 1.5 and ms <= HELD and _since >= PROBE):
		_try(LARGER, larger, ms)


## How many times as many pixels the size `to` has.
func _pixels(to: float) -> float:
	return pow(to / scale, 2.0)


func _try(what: int, to: float, ms: float) -> void:
	_before = scale
	_before_ms = ms
	_change(to)
	_trial = what


func _end_trial(ms: float, known: bool, card_is_it: bool) -> void:
	var what := _trial
	_trial = NONE
	var was := _before * _before
	var now := scale * scale
	if what == SMALLER:
		_tried += 1
		# a display hides how much more it brought once 60 frames in a second are there
		if _before_ms - ms >= HELPS * _before_ms * (1.0 - now / was) or ms <= HOLDS and _before_ms - ms >= LEAST_GAIN:
			_slope = (_before_ms - ms) / (was - now)
			_helped += 1
			_rests = REST
			_failed_ms = INF
			if ms < GOAL:      # the two sizes tell the one between them
				var best := floorf(sqrt(now + (GOAL - ms) / _slope) / STEP) * STEP
				if best > scale:
					_change(minf(_before, best))
			return
		_change(_before)
		_rest = _rests
		_failed_ms = _before_ms
		_rests = minf(MOST_REST, 2.0 * _rests)
	elif ms > HOLDS and (card_is_it or not known):
		_change(_before)
		_block = _blocks
		_blocks = minf(MOST_BLOCK, 2.0 * _blocks)
	else:
		_slope = maxf(0.0, (ms - _before_ms) / (now - was))


func _change(to: float) -> void:
	scale = to
	_settle = SETTLE
	_since = 0.0
	forget()


## A trial says nothing now: the size before it comes back, and the next one need not wait.
func _stop() -> void:
	if _trial != NONE:
		_trial = NONE
		_change(_before)
	forget()
