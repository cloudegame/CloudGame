extends RefCounted
## Рынок деревни. Цены раз в сутки сдвигаются по спросу, предложению и запасам.

const GOODS := ["food", "wood"]
const MIN_PRICE := 1.0
const MAX_PRICE := 50.0
const SELL_SPREAD := 0.9   # рынок покупает у жителей на 10% дешевле, чем продаёт
const SPOILAGE := 0.05     # доля запаса, которая портится за сутки
const TARGET_STOCK := 40   # нормальный запас товара на рынке
const PRICE_SMOOTHING := 0.4
const BASE_PRICES := {"food": 5.0, "wood": 4.0}

var prices := {"food": 5.0, "wood": 4.0}
var stock := {"food": 20, "wood": 20}
var _bought_today := {"food": 0, "wood": 0}
var _sold_today := {"food": 0, "wood": 0}


## Житель продаёт товар рынку. Возвращает полученные деньги.
func sell(good: String, amount: int) -> float:
	var income: float = prices[good] * amount * SELL_SPREAD
	stock[good] += amount
	_sold_today[good] += amount
	return income


func buy_cost(good: String, amount: int) -> float:
	return prices[good] * amount


## Житель покупает товар. Деньги списывает сам житель. false, если товара нет.
func buy(good: String, amount: int) -> bool:
	if stock[good] < amount:
		_bought_today[good] += amount  # неудовлетворённый спрос тоже толкает цену вверх
		return false
	stock[good] -= amount
	_bought_today[good] += amount
	return true


## Вызывается раз в сутки. Цена тянется к «справедливой»: чем меньше запас относительно
## нормы, тем дороже. Плавность не даёт ценам скакать.
func daily_update() -> void:
	for good in GOODS:
		var fair: float = BASE_PRICES[good] * (TARGET_STOCK + 5.0) / (stock[good] + 5.0)
		fair = clampf(fair, MIN_PRICE, MAX_PRICE)
		prices[good] = lerpf(prices[good], fair, PRICE_SMOOTHING)
		stock[good] = int(stock[good] * (1.0 - SPOILAGE))
		_bought_today[good] = 0
		_sold_today[good] = 0
