class_name CareerJson
extends RefCounted
## Small helpers for saving and loading career data as JSON.
##
## JSON has one number type, and Godot parses every number as a float, so a saved 3 comes back as 3.0. `ints()` turns
## whole-number floats back into ints, and `canon()` is the form two saves are compared in (ints where whole, keys sorted).


## Whole-number floats become ints again, recursively (so what was an int when saved is an int when loaded).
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


## A stable text form of any data (keys sorted, whole numbers as ints, floats at full precision): two things that
## hold the same data have the same canonical text.
static func canon(v: Variant) -> String:
	return JSON.stringify(ints(v), "", true, true)


## Big integers (a random generator state) do not survive a trip through a JSON double: they are stored as text.
static func big_to_text(n: int) -> String:
	return str(n)


static func big_from_text(s: Variant) -> int:
	return String(s).to_int()
