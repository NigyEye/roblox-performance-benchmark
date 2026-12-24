"""Build the importable model and example place from the canonical Luau sources."""
from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
EXAMPLES = ROOT / "examples"


def item(parent, class_name, name):
    node = ET.SubElement(parent, "Item", {"class": class_name})
    properties = ET.SubElement(node, "Properties")
    ET.SubElement(properties, "string", name="Name").text = name
    return node, properties


def field(parent, kind, name, value):
    ET.SubElement(parent, kind, name=name).text = str(value)


def group_field(parent, kind, name, fields):
    group = ET.SubElement(parent, kind, name=name)
    for channel, value in fields:
        ET.SubElement(group, channel).text = str(value)


def benchmark_model(parent):
    folder, _ = item(parent, "Folder", "PerformanceBenchmarkKit")
    for name in ("PerformanceBenchmark", "BenchmarkHud"):
        _, props = item(folder, "ModuleScript", name)
        field(props, "ProtectedString", "Source", (ROOT / "src" / f"{name}.luau").read_text(encoding="utf-8"))
    _, props = item(folder, "LocalScript", "RunBenchmark")
    field(props, "bool", "Disabled", "false")
    field(props, "ProtectedString", "Source", (EXAMPLES / "RunBenchmark.client.luau").read_text(encoding="utf-8"))


def part(parent, name, position, size, color):
    _, props = item(parent, "Part", name)
    field(props, "bool", "Anchored", "true")
    group_field(props, "Vector3", "size", zip(("X", "Y", "Z"), size))
    transform = list(zip(("X", "Y", "Z"), position))
    transform += [(f"R{i}{j}", int(i == j)) for i in range(3) for j in range(3)]
    group_field(props, "CoordinateFrame", "CFrame", transform)
    group_field(props, "Color3", "Color", zip(("R", "G", "B"), color))
    field(props, "token", "TopSurface", "0")
    field(props, "token", "BottomSurface", "0")


def write(xml, path):
    for index, node in enumerate(xml.iter("Item"), start=1):
        node.set("referent", f"RBX{index}")
    ET.indent(xml, space="  ")
    path.write_text(ET.tostring(xml, encoding="unicode") + "\n", encoding="utf-8", newline="\n")


def document():
    xml = ET.Element("roblox", version="4")
    ET.SubElement(xml, "External").text = "null"
    ET.SubElement(xml, "External").text = "nil"
    return xml


def main():
    model = document()
    benchmark_model(model)
    write(model, EXAMPLES / "PerformanceBenchmark.rbxmx")
    place = document()
    early, _ = item(place, "ReplicatedFirst", "ReplicatedFirst")
    benchmark_model(early)
    world, _ = item(place, "Workspace", "Workspace")
    part(world, "Slate platform", (0, -0.5, 0), (96, 1, 96), (0.18, 0.26, 0.25))
    for index in range(7):
        x = (index - 3) * 7
        height = 4 + index % 3 * 1.65
        part(world, f"Marker {index + 1}", (x, height / 2, -15), (3.8, height, 3.8), (0.23, 0.47, 0.38))
    part(world, "Copper reference", (0, 0.28, 2), (24, 0.5, 3.4), (0.48, 0.34, 0.21))
    _, spawn = item(world, "SpawnLocation", "Test spawn")
    field(spawn, "bool", "Anchored", "true")
    field(spawn, "bool", "Neutral", "true")
    group_field(spawn, "Vector3", "size", zip(("X", "Y", "Z"), (8, 1, 8)))
    group_field(spawn, "CoordinateFrame", "CFrame", list(zip(("X", "Y", "Z"), (0, 0.5, 14)))
                + [(f"R{i}{j}", int(i == j)) for i in range(3) for j in range(3)])
    write(place, EXAMPLES / "BenchmarkDemo.rbxlx")


if __name__ == "__main__":
    main()
