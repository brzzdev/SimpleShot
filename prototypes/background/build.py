"""PROTOTYPE, throwaway. Puts index.html and assets/ into one file: python3 build.py <output.html>"""
import base64, json, pathlib, sys
here = pathlib.Path(__file__).parent
kinds = {".jpg": "jpeg", ".png": "png"}
images = "".join(
    f'<img id="{f.stem}" alt="" src="data:image/{kinds[f.suffix]};base64,{base64.b64encode(f.read_bytes()).decode()}">'
    for f in sorted((here / "assets").iterdir()) if f.suffix in kinds)
page = (here / "index.html").read_text()
page = page.replace("/*MANIFEST*/null", json.dumps(json.loads((here / "assets/manifest.json").read_text())))
pathlib.Path(sys.argv[1]).write_text(page.replace("<!--ASSETS-->", images))
