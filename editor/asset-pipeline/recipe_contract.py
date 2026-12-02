"""JSON decoding rules shared by the offline fx2d import paths."""
import math


def number(x):
    return type(x) in (int, float) and math.isfinite(x)


def check_recipe(recipe):
    """Validate imported JSON against engine/fx2d's serialized layer types."""
    if not isinstance(recipe, dict) or not isinstance(recipe.get("layers"), list):
        raise ValueError("expected fx2d recipe layers")

    def int32(value):
        return (type(value) in (int, float) and -(2**31) <= value < 2**31
                and value == int(value))

    def array_of(value, check):
        return isinstance(value, list) and all(check(item) for item in value)

    for index, layer in enumerate(recipe["layers"]):
        if not isinstance(layer, dict) or not int32(layer.get("color")):
            raise ValueError(f"layer {index}: expected integer color")
        clock = layer.get("clock")
        # MoonBit decodes a nullary enum from its tag, ignoring trailing items.
        if isinstance(clock, list) and clock:
            clock = clock[0]
        if clock not in ("Presentation", "Simulation"):
            raise ValueError(f"layer {index}: invalid clock")
        pulse = layer.get("pulse")
        if not isinstance(pulse, dict) or not all(
            number(pulse.get(key)) for key in ("onset_ms", "duration_ms", "sampled_ms")
        ) or not array_of(pulse.get("samples"), number):
            raise ValueError(f"layer {index}: invalid pulse")
        brush = layer.get("brush")
        if not isinstance(brush, list) or len(brush) != 2 or not isinstance(brush[1], dict):
            raise ValueError(f"layer {index}: expected brush and parameters")
        tag, params = brush
        if tag == "Border":
            valid = number(params.get("stroke"))
        elif tag == "Sparks":
            valid = (int32(params.get("count")) and number(params.get("reach"))
                     and number(params.get("size")))
        elif tag == "Flipbook":
            valid = number(params.get("pixel")) and array_of(
                params.get("frames"), lambda frame: array_of(frame, lambda row: array_of(row, int32)))
        else:
            valid = False
        if not valid:
            raise ValueError(f"layer {index}: invalid brush parameters")
