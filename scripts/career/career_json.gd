class_name CareerJson
extends RefCounted
## Small helpers for saving and loading career data as JSON.
##
## JSON has one number type, and Godot parses every number as a float, so a saved 3 comes back as 3.0. `ints()` turns
## whole-number floats back into ints, and `canon()` is the form two saves are compared in (ints where whole, keys sorted).


## Whole-number floats become ints again, recursively (so what was an int when saved is an int when loaded).
## Rounds to a number of decimals in a way that prints and parses back to the very same double (snappedf does not: 11.1 comes out
## as 11.100000000000001). Use it for every float that is stored in a save.
static func q(x: float, decimals: int = 1) -> float:
	var p: float = pow(10.0, float(decimals))
	return roundf(x * p) / p


static func ints(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var f: float = v
			if f == floorf(f) and absf(f) < 1e15:
				return int(f)
			return f
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in v:
				out[k] = ints(v[k])
			return out
		TYPE_ARRAY:
			var arr: Array = []
			for x in v:
				arr.append(ints(x))
			return arr
	return v


## Every non-whole float rounded to 6 decimals, recursively. Godot parses a long (17 digit) float a hair off the double that was written,
## so an unrounded value (0.8240000000000001) would not match its own checksum on load: the save is rounded before it is checksummed.
static func tidy(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var f: float = v
			if f != floorf(f) and absf(f) < 1e9:
				return roundf(f * 1000000.0) / 1000000.0
			return f
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in v:
				out[k] = tidy(v[k])
			return out
		TYPE_ARRAY:
			var arr: Array = []
			for x in v:
				arr.append(tidy(x))
			return arr
	return v


## A stable text form of any data (keys sorted, whole numbers as ints, floats at full precision): two things that
## hold the same data have the same canonical text.
static func canon(v: Variant) -> String:
	return JSON.stringify(ints(v), "", true, true)


## Big integers (a random generator state) do not survive a trip through a JSON double: they are stored as text.
static func big_to_text(n: int) -> String:
	return str(n)


static func big_from_text(s: Variant) -> int:
	return String(s).to_int()
