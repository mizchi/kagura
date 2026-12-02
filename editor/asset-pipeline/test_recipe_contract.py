import json
from pathlib import Path
import shutil
import subprocess
import unittest

from recipe_contract import check_recipe

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
BASE = json.loads((HERE / 'example/landing/dust.json').read_text())['layers'][0]
CASES = [
    ({'color': n}, ok) for n, ok in [
        (1, True), (1.0, True), (1.5, False), (False, False),
        (-(2**31), True), (2**31 - 1, True), (2**31, False), (-(2**31) - 1, False),
    ]
] + [
    ({'clock': clock}, ok) for clock, ok in [
        ('Presentation', True), ('Simulation', True), (['Simulation'], True),
        (['Simulation', 'extra'], True), ([], False), ('Wall', False), ([1], False),
    ]
] + [
    ({'brush': ['Border', {'stroke': 1}]}, True),
    ({'brush': ['Sparks', {'count': 2.0, 'reach': 3, 'size': 1}]}, True),
    ({'brush': ['Flipbook', {'frames': [[[0, 255.0]]], 'pixel': 1}]}, True),
    ({'brush': ['Flipbook', {'frames': [[[0.5]]], 'pixel': 1}]}, False),
    ({'pulse': {}}, False),
]


class RecipeContract(unittest.TestCase):
    def test_import(self):
        for patch, expected in CASES:
            with self.subTest(patch=patch):
                recipe = {'layers': [BASE | patch]}
                if expected:
                    check_recipe(recipe)
                else:
                    with self.assertRaises(ValueError):
                        check_recipe(recipe)

    @unittest.skipUnless(shutil.which('moon'), 'MoonBit toolchain required')
    def test_production_decoder(self):
        # Build once. Empty ages exercise decoding without drawing large inputs.
        subprocess.run(['moon', 'build', 'editor/asset-pipeline/sample', '--target', 'js'],
                       cwd=ROOT, check=True)
        module = ROOT / '_build/js/debug/build/mizchi/kagura/editor/asset-pipeline/sample/sample.js'
        for patch, expected in CASES:
            with self.subTest(patch=patch):
                data = {'recipe': {'layers': [BASE | patch]}, 'ages_ms': [],
                        'anchor': {'x': 0, 'y': 0, 'width': 1, 'height': 1, 'angle': 0}}
                result = subprocess.run(['node', module], input=json.dumps(data),
                                        text=True, capture_output=True)
                self.assertEqual(result.returncode == 0, expected, result.stderr)
