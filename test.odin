package tiledxo

import "core:encoding/xml"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

main :: proc() {
	if len(os.args) < 3 {
		print_usage()
		os.exit(1)
	}

	command := os.args[1]
	file_path := os.args[2]

	switch command {
	case "map":
		test_map_parsing(file_path)
	case "tileset":
		test_tileset_parsing(file_path)
	case "resolver":
		test_resolver(file_path)
	case:
		fmt.println("Unknown command:", command)
		print_usage()
		os.exit(1)
	}
}

print_usage :: proc() {
	fmt.println("Usage: test <command> <file>")
	fmt.println()
	fmt.println("Commands:")
	fmt.println("  map <file.tmx>       - Parse and display TMX map file")
	fmt.println("  tileset <file.tsx>   - Parse and display TSX tileset file")
	fmt.println("  resolver <file.tmx>  - Test resolver callbacks with a map file")
	fmt.println()
	fmt.println("Examples:")
	fmt.println("  test map level1.tmx")
	fmt.println("  test tileset tiles.tsx")
	fmt.println("  test resolver level1.tmx")
}

// File reading resolver for testing
file_resolver_read :: proc(source: string) -> ([]byte, bool) {
	fmt.println("[Resolver] Reading file:", source)
	data, ok := os.read_entire_file(source)
	if !ok {
		fmt.println("[Resolver] ERROR: Failed to read file:", source)
		return nil, false
	}
	fmt.println("[Resolver] Successfully read", len(data), "bytes")
	return data, true
}

// Tileset resolver for testing
file_resolver_tileset :: proc(source: string) -> (TiledTileset, bool) {
	fmt.println("[Resolver] Resolving external tileset:", source)

	// Create a resolver for the tileset file
	resolver := TiledResolver {
		resolve_resource = file_resolver_read,
	}

	// Read the tileset file
	data, ok := file_resolver_read(source)
	if !ok {
		return {}, false
	}
	defer delete(data)

	// Parse the tileset (we'll need a helper function for this)
	tileset, parse_ok := parse_external_tileset(data, source, &resolver)
	if !parse_ok {
		fmt.println("[Resolver] ERROR: Failed to parse tileset:", source)
		return {}, false
	}

	fmt.println("[Resolver] Successfully resolved tileset:", tileset.name)
	return tileset, true
}

// Custom type resolver for testing
file_resolver_custom_type :: proc(
	propertytype: string,
	definition: []TiledProperty,
	value_properties: []TiledProperty,
) -> ^CustomTypeObject {
	fmt.println("[Resolver] Resolving custom type:", propertytype)
	fmt.println("[Resolver] Definition properties:", len(definition))
	fmt.println("[Resolver] Value properties:", len(value_properties))

	// For testing, we just print the properties and return nil
	for prop in definition {
		fmt.println("  - Definition:", prop.name, ":", prop.type)
	}
	for prop in value_properties {
		fmt.println("  - Value:", prop.name, "=", prop.value)
	}

	return nil
}

test_map_parsing :: proc(file_path: string) {
	fmt.println("=== Testing Map Parsing ===")
	fmt.println("File:", file_path)
	fmt.println()

	resolver := TiledResolver {
		resolve_resource    = file_resolver_read,
		resolve_tileset     = file_resolver_tileset,
		resolve_custom_type = file_resolver_custom_type,
	}

	map_data, ok := resolve_map(&resolver, file_path)
	if !ok {
		fmt.println("ERROR: Failed to parse map")
		os.exit(1)
	}

	fmt.println()
	fmt.println("=== Map Parsed Successfully ===")
	print_map_info(map_data)
}

test_tileset_parsing :: proc(file_path: string) {
	fmt.println("=== Testing Tileset Parsing ===")
	fmt.println("File:", file_path)
	fmt.println()

	resolver := TiledResolver {
		resolve_resource = file_resolver_read,
	}

	data, ok := file_resolver_read(file_path)
	if !ok {
		fmt.println("ERROR: Failed to read tileset file")
		os.exit(1)
	}
	defer delete(data)

	tileset, parse_ok := parse_external_tileset(data, file_path, &resolver)
	if !parse_ok {
		fmt.println("ERROR: Failed to parse tileset")
		os.exit(1)
	}

	fmt.println()
	fmt.println("=== Tileset Parsed Successfully ===")
	print_tileset_info(tileset)
}

test_resolver :: proc(file_path: string) {
	fmt.println("=== Testing Resolver Callbacks ===")
	fmt.println("File:", file_path)
	fmt.println()

	call_count_resource := 0
	call_count_tileset := 0
	call_count_custom := 0

	// Wrapper to count calls
	counting_resolver_read :: proc(source: string, count: ^int) -> ([]byte, bool) {
		count^ += 1
		fmt.println("[Call #", count^, "] resolve_resource:", source)
		return file_resolver_read(source)
	}

	counting_resolver_tileset :: proc(source: string, count: ^int) -> (TiledTileset, bool) {
		count^ += 1
		fmt.println("[Call #", count^, "] resolve_tileset:", source)
		return file_resolver_tileset(source)
	}

	resolver := TiledResolver {
		resolve_resource = proc(source: string) -> ([]byte, bool) {
			return file_resolver_read(source)
		},
		resolve_tileset = proc(source: string) -> (TiledTileset, bool) {
			return file_resolver_tileset(source)
		},
		resolve_custom_type = proc(
			propertytype: string,
			definition: []TiledProperty,
			value_properties: []TiledProperty,
		) -> ^CustomTypeObject {
			return file_resolver_custom_type(propertytype, definition, value_properties)
		},
	}

	map_data, ok := resolve_map(&resolver, file_path)
	if !ok {
		fmt.println("ERROR: Failed to parse map")
		os.exit(1)
	}

	fmt.println()
	fmt.println("=== Resolver Test Complete ===")
	fmt.println("Total tileset resolver calls:", call_count_tileset)
	fmt.println("Total custom type resolver calls:", call_count_custom)
	fmt.println()
	print_map_info(map_data)
}

print_map_info :: proc(map_data: TiledMap) {
	fmt.println("Map Information:")
	fmt.println("  Version:", map_data.version)
	fmt.println("  Tiled Version:", map_data.tiledversion)
	fmt.println("  Orientation:", map_data.orientation)
	fmt.println("  Render Order:", map_data.renderorder)
	fmt.println("  Size:", map_data.width, "x", map_data.height)
	fmt.println("  Tile Size:", map_data.tilewidth, "x", map_data.tileheight)

	if map_data.infinite {
		fmt.println("  Infinite: Yes")
	}

	if map_data.class != "" {
		fmt.println("  Class:", map_data.class)
	}

	fmt.println()
	fmt.println("  Tilesets:", len(map_data.tilesets))
	for tileset, i in map_data.tilesets {
		fmt.println("    [", i, "]", tileset.name)
		fmt.println("        First GID:", tileset.firstgid)
		if tileset.source != "" {
			fmt.println("        Source:", tileset.source)
		}
		fmt.println("        Tile Size:", tileset.tilewidth, "x", tileset.tileheight)
		fmt.println("        Tile Count:", tileset.tilecount)
		fmt.println("        Columns:", tileset.columns)
		if tileset.image.source != "" {
			fmt.println("        Image:", tileset.image.source)
			fmt.println("        Image Size:", tileset.image.width, "x", tileset.image.height)
		}
	}

	fmt.println()
	fmt.println("  Layers:", len(map_data.layers))
	for layer, i in map_data.layers {
		fmt.println("    [", i, "]", layer.name)
		fmt.println("        ID:", layer.id)
		fmt.println("        Type:", layer.type)
		fmt.println("        Size:", layer.width, "x", layer.height)
		fmt.println("        Position:", layer.x, ",", layer.y)
		fmt.println("        Opacity:", layer.opacity)
		fmt.println("        Visible:", layer.visible)
		if layer.data.encoding != "" {
			fmt.println("        Data Encoding:", layer.data.encoding)
			if layer.data.compression != "" {
				fmt.println("        Data Compression:", layer.data.compression)
			}
		}
		fmt.println("        Chunks:", len(layer.chunks))
	}

	fmt.println()
	fmt.println("  Object Groups:", len(map_data.object_groups))
	for group, i in map_data.object_groups {
		fmt.println("    [", i, "]", group.name)
		fmt.println("        ID:", group.id)
		fmt.println("        Objects:", len(group.objects))
		for obj, j in group.objects {
			fmt.println("          [", j, "]", obj.name)
			fmt.println("              Type:", obj.type)
			fmt.println("              Position:", obj.x, ",", obj.y)
			fmt.println("              Size:", obj.width, "x", obj.height)
			if obj.gid != 0 {
				fmt.println("              GID:", obj.gid)
			}
		}
	}

	fmt.println()
	fmt.println("  Groups:", len(map_data.groups))
	for group, i in map_data.groups {
		fmt.println("    [", i, "]", group.name)
		fmt.println("        ID:", group.id)
	}

	fmt.println()
	fmt.println("  Properties:", len(map_data.properties))
	for prop in map_data.properties {
		fmt.print("    ", prop.name, " (", prop.type, ")")
		if prop.propertytype != "" {
			fmt.print(" [", prop.propertytype, "]")
		}
		fmt.print(" = ")
		switch v in prop.value {
		case string:
			fmt.println("\"", v, "\"", sep = "")
		case int:
			fmt.println(v)
		case f32:
			fmt.println(v)
		case bool:
			fmt.println(v)
		}
	}
}

print_tileset_info :: proc(tileset: TiledTileset) {
	fmt.println("Tileset Information:")
	fmt.println("  Name:", tileset.name)
	fmt.println("  Class:", tileset.class)
	fmt.println("  Tile Size:", tileset.tilewidth, "x", tileset.tileheight)
	fmt.println("  Spacing:", tileset.spacing)
	fmt.println("  Margin:", tileset.margin)
	fmt.println("  Tile Count:", tileset.tilecount)
	fmt.println("  Columns:", tileset.columns)

	if tileset.objectalignment != "" {
		fmt.println("  Object Alignment:", tileset.objectalignment)
	}
	if tileset.tilerendersize != "" {
		fmt.println("  Tile Render Size:", tileset.tilerendersize)
	}
	if tileset.fillmode != "" {
		fmt.println("  Fill Mode:", tileset.fillmode)
	}

	if tileset.image.source != "" {
		fmt.println()
		fmt.println("  Image:")
		fmt.println("    Source:", tileset.image.source)
		fmt.println("    Size:", tileset.image.width, "x", tileset.image.height)
		if tileset.image.format != "" {
			fmt.println("    Format:", tileset.image.format)
		}
		if tileset.image.trans != "" {
			fmt.println("    Transparent Color:", tileset.image.trans)
		}
	}

	fmt.println()
	fmt.println("  Tiles:", len(tileset.tiles))
	for tile, i in tileset.tiles {
		if i >= 5 {
			fmt.println("  ... and", len(tileset.tiles) - 5, "more tiles")
			break
		}
		fmt.println("    [", tile.id, "]")
		if tile.type != "" {
			fmt.println("        Type:", tile.type)
		}
		if tile.class != "" {
			fmt.println("        Class:", tile.class)
		}
		if len(tile.animation.frames) > 0 {
			fmt.println("        Animation:", len(tile.animation.frames), "frames")
		}
		if len(tile.properties) > 0 {
			fmt.println("        Properties:", len(tile.properties))
		}
	}

	if len(tileset.wangsets) > 0 {
		fmt.println()
		fmt.println("  Wang Sets:", len(tileset.wangsets))
		for wangset, i in tileset.wangsets {
			fmt.println("    [", i, "]", wangset.name)
			fmt.println("        Type:", wangset.type)
			fmt.println("        Colors:", len(wangset.colors))
			fmt.println("        Wang Tiles:", len(wangset.wangtiles))
		}
	}

	if len(tileset.properties) > 0 {
		fmt.println()
		fmt.println("  Properties:", len(tileset.properties))
		for prop in tileset.properties {
			fmt.print("    ", prop.name, " (", prop.type, ") = ")
			switch v in prop.value {
			case string:
				fmt.println("\"", v, "\"", sep = "")
			case int:
				fmt.println(v)
			case f32:
				fmt.println(v)
			case bool:
				fmt.println(v)
			}
		}
	}
}

// Helper to parse external tileset files
parse_external_tileset :: proc(
	data: []byte,
	source: string,
	resolver: ^TiledResolver,
) -> (
	TiledTileset,
	bool,
) {
	doc, err := xml.parse(data)
	if err != .None {
		return {}, false
	}
	defer xml.destroy(doc)

	if doc.element_count == 0 {
		return {}, false
	}

	root := doc.elements[0]
	if root.ident != "tileset" {
		return {}, false
	}

	// Parse the tileset element
	tileset, ok := parse_tileset(doc, 0, resolver)
	return tileset, ok
}
