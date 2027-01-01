class_name WorksWheel
extends SeatWheel
## The wheel of the walls: the pieces with their price, the turrets of the stock, the money of the player in the middle.

var money := 0
var _ls: Array[int] = []
var _stock: Array[int] = []        ## turrets in the stock, behind the pieces


## `ls` = the price of each kind; `turrets` = the module, null = this server has none.
func open_with(walls: Dictionary, purse: int, first: int, ls: Array, turrets: Node = null) -> void:
	money = purse
	var names: Array[String] = []
	var prices: Array[String] = []
	_ls.assign(ls)
	_stock.clear()
	for k: Dictionary in walls.kinds:
		names.append(I18n.text("works." + k.id))
		prices.append(Shops.price(_ls[names.size() - 1]))
	for k in mini(3, turrets.kinds.size()) if turrets else 0:
		_stock.append(turrets.stocked(k))
		names.append(Turret.kind_name(k))
		prices.append("× %d" % _stock[-1])
	show_for(names, prices, 0, mini(first, names.size() - 1))


func count() -> int:
	return _names.size()


func step(by: int) -> void:
	hover = posmod(hover + by, _names.size())
	queue_redraw()


func pick(i: int) -> void:
	hover = i


func _draw() -> void:
	super()
	_write(I18n.text("works.purse", {"money": Shops.price(money)}), size / 2.0 + Vector2(0, 42), 17, Color(1, 1, 1, 0.8) if hover >= _ls.size() or money >= _ls[hover] else PeopleUi.RED, 2.0 * (R_IN - 24.0))


func _key(i: int) -> String:
	return Binds.label("Digit%d" % (i + 1)) if i < 5 else str(i + 1)


## The piece from the front, or a turret of the stock.
func _icon(at: Vector2, i: int, _scale: float, alpha: float) -> void:
	if i >= _ls.size():
		var k := i - _ls.size()
		Glyphs.stamp(self, ["tur_sg", "tur_mg", "tur_mk"][k], at, 62.0, 0.0, Color(1, 1, 1, alpha * (1.0 if _stock[k] else 0.35)))
		return
	if i == WorksLayout.NEST:
		var shade := Color(1, 1, 1, alpha * (1.0 if money >= _ls[i] else 0.4))
		Glyphs.stamp(self, "kpvt", at + Vector2(0, -14), 66.0, 0.0, shade)
		Glyphs.stamp(self, "wall.low", at + Vector2(0, 12), 84.0, 0.0, shade)
		return
	Glyphs.stamp(self, "wall." + Sacks.KINDS[i], at, 84.0, 0.0, Color(1, 1, 1, alpha * (1.0 if money >= _ls[i] else 0.4)))
