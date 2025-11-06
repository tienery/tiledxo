package tiledxo

import "core:encoding/xml"
import "core:fmt"
import "core:mem"
import "core:strconv"
import "core:strings"

CustomTypeObject :: struct {}

CustomType :: struct($T: typeid) {
	value: T,
}

TiledResolver :: struct {
	/*
    Resolve a tileset from a file path and return a TiledTileset struct if successful.
    */
	resolve_tileset:         proc(source: string) -> (TiledTileset, bool),
	/*
    Resolve a resource from a file path and return a []byte slice if successful.
    */
	resolve_resource:        proc(source: string) -> ([]byte, bool),
	/*
    Resolve a custom type from properties inside a Tiled (TMX) file.
    propertytype: The name of the custom type from Tiled
    definition: The property definitions for this custom type
    value_properties: The actual property values to unmarshal
    Returns a pointer to the custom type instance if successful
    */
	resolve_custom_type:     proc(
		propertytype: string,
		definition: []TiledProperty,
		value_properties: []TiledProperty,
	) -> ^CustomTypeObject,

	// Maps propertytype name -> its property definitions from Tiled
	custom_type_definitions: map[string][]TiledProperty,
}

setup_resolver :: proc() -> TiledResolver {
	return {}
}

/*
Parse a TMX map file using the provided resolver.
source: Path to the TMX file to parse
resolver: Resolver with callbacks for external resources and custom types
*/
resolve_map :: proc(resolver: ^TiledResolver, source: string) -> (TiledMap, bool) {
	if resolver.resolve_resource == nil {
		return {}, false
	}

	data, ok := resolver.resolve_resource(source)
	if !ok {
		return {}, false
	}
	defer delete(data)

	doc, err := xml.parse(data)
	if err != .None {
		return {}, false
	}
	defer xml.destroy(doc)

	if doc.element_count == 0 {
		return {}, false
	}

	root := doc.elements[0]
	if root.ident != "map" {
		return {}, false
	}

	result: TiledMap

	// Parse map attributes
	for attrib in root.attribs {
		switch attrib.key {
		case "version":
			result.version = strings.clone(attrib.val)
		case "tiledversion":
			result.tiledversion = strings.clone(attrib.val)
		case "class":
			result.class = strings.clone(attrib.val)
		case "orientation":
			result.orientation = strings.clone(attrib.val)
		case "renderorder":
			result.renderorder = strings.clone(attrib.val)
		case "compressionlevel":
			result.compressionlevel, _ = strconv.parse_int(attrib.val)
		case "width":
			result.width, _ = strconv.parse_int(attrib.val)
		case "height":
			result.height, _ = strconv.parse_int(attrib.val)
		case "tilewidth":
			result.tilewidth, _ = strconv.parse_int(attrib.val)
		case "tileheight":
			result.tileheight, _ = strconv.parse_int(attrib.val)
		case "hexsidelength":
			result.hexsidelength, _ = strconv.parse_int(attrib.val)
		case "staggeraxis":
			result.staggeraxis = strings.clone(attrib.val)
		case "staggerindex":
			result.staggerindex = strings.clone(attrib.val)
		case "parallaxoriginx":
			result.parallaxoriginx, _ = strconv.parse_int(attrib.val)
		case "parallaxoriginy":
			result.parallaxoriginy, _ = strconv.parse_int(attrib.val)
		case "backgroundcolor":
			if len(attrib.val) > 0 && attrib.val[0] == '#' {
				result.backgroundcolor = uint(
					strconv.parse_u64_of_base(attrib.val[1:], 16) or_else 0,
				)
			}
		case "nextlayerid":
			result.nextlayerid, _ = strconv.parse_int(attrib.val)
		case "nextobjectid":
			result.nextobjectid, _ = strconv.parse_int(attrib.val)
		case "infinite":
			result.infinite = attrib.val == "1"
		}
	}

	// Parse child elements
	tilesets := make([dynamic]TiledTileset, context.allocator)
	layers := make([dynamic]TiledLayer, context.allocator)
	object_groups := make([dynamic]TiledObjectGroup, context.allocator)
	groups := make([dynamic]TiledGroup, context.allocator)
	properties := make([dynamic]TiledProperty, context.allocator)

	for value in root.value {
		child_id, ok := value.(xml.Element_ID)
		if !ok {
			continue
		}
		child := doc.elements[child_id]

		switch child.ident {
		case "tileset":
			tileset, ts_ok := parse_tileset(doc, child_id, resolver)
			if ts_ok {
				append(&tilesets, tileset)
			}
		case "layer":
			layer, l_ok := parse_layer(doc, child_id, resolver)
			if l_ok {
				append(&layers, layer)
			}
		case "objectgroup":
			objgroup, og_ok := parse_object_group(doc, child_id, resolver)
			if og_ok {
				append(&object_groups, objgroup)
			}
		case "group":
			group, g_ok := parse_group(doc, child_id, resolver)
			if g_ok {
				append(&groups, group)
			}
		case "properties":
			props := parse_properties(doc, child_id, resolver)
			for prop in props {
				append(&properties, prop)
			}
			delete(props)
		}
	}

	result.tilesets = tilesets[:]
	result.layers = layers[:]
	result.object_groups = object_groups[:]
	result.groups = groups[:]
	result.properties = properties[:]

	return result, true
}

TiledMap :: struct {
	version:          string,
	tiledversion:     string,
	class:            string,
	orientation:      string,
	renderorder:      string,
	compressionlevel: int,
	width:            int,
	height:           int,
	tilewidth:        int,
	tileheight:       int,
	hexsidelength:    int,
	staggeraxis:      string,
	staggerindex:     string,
	parallaxoriginx:  int,
	parallaxoriginy:  int,
	backgroundcolor:  uint,
	nextlayerid:      int,
	nextobjectid:     int,
	infinite:         bool,
	properties:       []TiledProperty,
	tilesets:         []TiledTileset,
	layers:           []TiledLayer,
	object_groups:    []TiledObjectGroup,
	groups:           []TiledGroup,
}

TiledTileset :: struct {
	firstgid:        int,
	source:          string,
	name:            string,
	class:           string,
	tilewidth:       int,
	tileheight:      int,
	spacing:         int,
	margin:          int,
	tilecount:       int,
	columns:         int,
	objectalignment: string,
	tilerendersize:  string,
	fillmode:        string,
	tileoffset:      TileOffset,
	grid:            TilesetGrid,
	image:           TilesetImage,
	tiles:           []TilesetTile,
	wangsets:        []TiledWangset,
	properties:      []TiledProperty,
}

TileOffset :: struct {
	x: int,
	y: int,
}

TilesetGrid :: struct {
	orientation: string,
	width:       int,
	height:      int,
}

TilesetImage :: struct {
	format: string,
	source: string,
	trans:  string,
	width:  int,
	height: int,
}

TilesetTile :: struct {
	id:          int,
	type:        string,
	class:       string,
	probability: int,
	x:           int,
	y:           int,
	width:       int,
	height:      int,
	image:       TilesetImage,
	animation:   TiledAnimation,
	properties:  []TiledProperty,
}

TiledAnimation :: struct {
	frames: []TiledAnimationFrame,
}

TiledAnimationFrame :: struct {
	tileid:   int,
	duration: int,
}

TiledWangset :: struct {
	name:       string,
	class:      string,
	type:       string,
	tile:       int,
	colors:     []TiledWangColor,
	wangtiles:  []TiledWangTile,
	properties: []TiledProperty,
}

TiledWangColor :: struct {
	name:        string,
	class:       string,
	type:        string,
	tile:        int,
	probability: int,
}

TiledWangTile :: struct {
	tileid: int,
	wangid: string,
}

TiledLayer :: struct {
	id:         int,
	name:       string,
	class:      string,
	type:       string,
	x:          int,
	y:          int,
	width:      int,
	height:     int,
	opacity:    f32,
	visible:    bool,
	tintcolor:  string,
	offsetx:    int,
	offsety:    int,
	parallaxx:  int,
	parallaxy:  int,
	data:       TiledLayerData,
	chunks:     []TiledChunk,
	properties: []TiledProperty,
}

B64_DATA :: distinct i32le

TiledLayerData :: struct {
	encoding:    string,
	compression: string,
	content:     union {
		string,
		[]B64_DATA,
	},
}

TiledChunk :: struct {
	x:           int,
	y:           int,
	width:       int,
	height:      int,
	encoding:    string,
	compression: string,
	content:     union {
		string,
		[]B64_DATA,
	},
	tiles:       []TiledTile,
}

TiledProperties :: struct {
	properties: []TiledProperty,
}

TiledProperty :: struct {
	name:         string,
	type:         string,
	propertytype: string,
	value:        union {
		string,
		int,
		f32,
		bool,
	},
}

TiledTile :: struct {
	gid: int,
}

TiledObjectGroup :: struct {
	id:         int,
	name:       string,
	class:      string,
	type:       string,
	color:      string,
	x:          int,
	y:          int,
	width:      int,
	height:     int,
	opacity:    f32,
	visible:    bool,
	tintcolor:  string,
	offsetx:    int,
	offsety:    int,
	parallaxx:  int,
	parallaxy:  int,
	draworder:  string,
	properties: TiledProperties,
	objects:    []TiledObject,
}

TiledObject :: struct {
	id:         int,
	name:       string,
	type:       string,
	x:          int,
	y:          int,
	width:      int,
	height:     int,
	rotation:   int,
	gid:        int,
	visible:    bool,
	template:   string,
	properties: TiledProperties,
}

TiledEllipse :: struct {
	x:      int,
	y:      int,
	width:  int,
	height: int,
}

TiledGroup :: struct {
	id:         int,
	name:       string,
	class:      string,
	offsetx:    int,
	offsety:    int,
	parallaxx:  int,
	parallaxy:  int,
	opacity:    f32,
	visible:    bool,
	tintcolor:  string,
	properties: TiledProperties,
}

/*
Convert a `TiledProperty` to a typed struct using polymorphism.
*/
unmarshal_property :: proc(ref: ^$T, property: ^TiledProperty) -> bool {
	switch &v in property.value {
	case string:
		when type_of(ref^) == string {
			ref^ = strings.clone(v)
			return true
		}
	case int:
		when type_of(ref^) == int {
			ref^ = v
			return true
		}
	case f32:
		when type_of(ref^) == f32 {
			ref^ = v
			return true
		}
	case bool:
		when type_of(ref^) == bool {
			ref^ = v
			return true
		}
	}
	return false
}

// Helper function to get attribute value
get_attrib :: proc(element: ^xml.Element, key: string) -> (string, bool) {
	for attrib in element.attribs {
		if attrib.key == key {
			return attrib.val, true
		}
	}
	return "", false
}

// Parse properties element
parse_properties :: proc(
	doc: ^xml.Document,
	element_id: xml.Element_ID,
	resolver: ^TiledResolver,
) -> []TiledProperty {
	element := doc.elements[element_id]
	properties := make([dynamic]TiledProperty, context.allocator)

	for value in element.value {
		child_id, ok := value.(xml.Element_ID)
		if !ok {
			continue
		}
		child := doc.elements[child_id]
		if child.ident != "property" {
			continue
		}

		prop: TiledProperty
		prop_name := ""
		prop_type := "string"
		prop_propertytype := ""
		prop_value := ""

		for attrib in child.attribs {
			switch attrib.key {
			case "name":
				prop_name = strings.clone(attrib.val)
			case "type":
				prop_type = attrib.val
			case "propertytype":
				prop_propertytype = attrib.val
			case "value":
				prop_value = attrib.val
			}
		}

		prop.name = prop_name
		prop.type = prop_type
		prop.propertytype = prop_propertytype

		// Parse value based on type
		switch prop_type {
		case "string", "file", "color":
			prop.value = strings.clone(prop_value)
		case "int":
			prop.value, _ = strconv.parse_int(prop_value)
		case "float":
			prop.value, _ = strconv.parse_f32(prop_value)
		case "bool":
			prop.value = prop_value == "true"
		case "object":
			prop.value, _ = strconv.parse_int(prop_value)
		case:
			prop.value = strings.clone(prop_value)
		}

		// Handle custom types
		if prop_propertytype != "" && resolver.resolve_custom_type != nil {
			if definition, ok := resolver.custom_type_definitions[prop_propertytype]; ok {
				// Get the value properties for this custom type instance
				value_props := make([dynamic]TiledProperty, context.allocator)
				// In this context, the property itself might contain nested properties
				// For now we pass empty value props - this would need to be extended
				// based on how Tiled actually stores custom type instance data
				custom_obj := resolver.resolve_custom_type(
					prop_propertytype,
					definition,
					value_props[:],
				)
				delete(value_props)
			}
		}

		append(&properties, prop)
	}

	return properties[:]
}

// Parse tileset element
parse_tileset :: proc(
	doc: ^xml.Document,
	element_id: xml.Element_ID,
	resolver: ^TiledResolver,
) -> (
	TiledTileset,
	bool,
) {
	element := doc.elements[element_id]
	tileset: TiledTileset

	// Check if this is an external tileset reference
	source, has_source := get_attrib(&element, "source")
	if has_source && resolver.resolve_tileset != nil {
		// External tileset - resolve it
		external_tileset, ok := resolver.resolve_tileset(source)
		if !ok {
			return {}, false
		}
		tileset = external_tileset
	}

	// Parse attributes
	for attrib in element.attribs {
		switch attrib.key {
		case "firstgid":
			tileset.firstgid, _ = strconv.parse_int(attrib.val)
		case "source":
			tileset.source = strings.clone(attrib.val)
		case "name":
			tileset.name = strings.clone(attrib.val)
		case "class":
			tileset.class = strings.clone(attrib.val)
		case "tilewidth":
			tileset.tilewidth, _ = strconv.parse_int(attrib.val)
		case "tileheight":
			tileset.tileheight, _ = strconv.parse_int(attrib.val)
		case "spacing":
			tileset.spacing, _ = strconv.parse_int(attrib.val)
		case "margin":
			tileset.margin, _ = strconv.parse_int(attrib.val)
		case "tilecount":
			tileset.tilecount, _ = strconv.parse_int(attrib.val)
		case "columns":
			tileset.columns, _ = strconv.parse_int(attrib.val)
		case "objectalignment":
			tileset.objectalignment = strings.clone(attrib.val)
		case "tilerendersize":
			tileset.tilerendersize = strings.clone(attrib.val)
		case "fillmode":
			tileset.fillmode = strings.clone(attrib.val)
		}
	}

	// If this was an external reference, we're done
	if has_source {
		return tileset, true
	}

	// Parse child elements
	tiles := make([dynamic]TilesetTile, context.allocator)
	wangsets := make([dynamic]TiledWangset, context.allocator)
	properties := make([dynamic]TiledProperty, context.allocator)

	for value in element.value {
		child_id, ok := value.(xml.Element_ID)
		if !ok {
			continue
		}
		child := doc.elements[child_id]

		switch child.ident {
		case "tileoffset":
			for attrib in child.attribs {
				switch attrib.key {
				case "x":
					tileset.tileoffset.x, _ = strconv.parse_int(attrib.val)
				case "y":
					tileset.tileoffset.y, _ = strconv.parse_int(attrib.val)
				}
			}
		case "grid":
			for attrib in child.attribs {
				switch attrib.key {
				case "orientation":
					tileset.grid.orientation = strings.clone(attrib.val)
				case "width":
					tileset.grid.width, _ = strconv.parse_int(attrib.val)
				case "height":
					tileset.grid.height, _ = strconv.parse_int(attrib.val)
				}
			}
		case "image":
			tileset.image = parse_image(doc, child_id)
		case "tile":
			tile, tile_ok := parse_tileset_tile(doc, child_id, resolver)
			if tile_ok {
				append(&tiles, tile)
			}
		case "wangsets":
			for wangset_value in child.value {
				wangset_id, wangset_ok := wangset_value.(xml.Element_ID)
				if !wangset_ok {
					continue
				}
				wangset_elem := doc.elements[wangset_id]
				if wangset_elem.ident == "wangset" {
					wangset := parse_wangset(doc, wangset_id, resolver)
					append(&wangsets, wangset)
				}
			}
		case "properties":
			props := parse_properties(doc, child_id, resolver)
			for prop in props {
				append(&properties, prop)
			}
			delete(props)
		}
	}

	tileset.tiles = tiles[:]
	tileset.wangsets = wangsets[:]
	tileset.properties = properties[:]

	return tileset, true
}

// Parse image element
parse_image :: proc(doc: ^xml.Document, element_id: xml.Element_ID) -> TilesetImage {
	element := doc.elements[element_id]
	image: TilesetImage

	for attrib in element.attribs {
		switch attrib.key {
		case "format":
			image.format = strings.clone(attrib.val)
		case "source":
			image.source = strings.clone(attrib.val)
		case "trans":
			image.trans = strings.clone(attrib.val)
		case "width":
			image.width, _ = strconv.parse_int(attrib.val)
		case "height":
			image.height, _ = strconv.parse_int(attrib.val)
		}
	}

	return image
}

// Parse tileset tile element
parse_tileset_tile :: proc(
	doc: ^xml.Document,
	element_id: xml.Element_ID,
	resolver: ^TiledResolver,
) -> (
	TilesetTile,
	bool,
) {
	element := doc.elements[element_id]
	tile: TilesetTile

	for attrib in element.attribs {
		switch attrib.key {
		case "id":
			tile.id, _ = strconv.parse_int(attrib.val)
		case "type":
			tile.type = strings.clone(attrib.val)
		case "class":
			tile.class = strings.clone(attrib.val)
		case "probability":
			tile.probability, _ = strconv.parse_int(attrib.val)
		case "x":
			tile.x, _ = strconv.parse_int(attrib.val)
		case "y":
			tile.y, _ = strconv.parse_int(attrib.val)
		case "width":
			tile.width, _ = strconv.parse_int(attrib.val)
		case "height":
			tile.height, _ = strconv.parse_int(attrib.val)
		}
	}

	properties := make([dynamic]TiledProperty, context.allocator)

	for value in element.value {
		child_id, ok := value.(xml.Element_ID)
		if !ok {
			continue
		}
		child := doc.elements[child_id]

		switch child.ident {
		case "image":
			tile.image = parse_image(doc, child_id)
		case "animation":
			tile.animation = parse_animation(doc, child_id)
		case "properties":
			props := parse_properties(doc, child_id, resolver)
			for prop in props {
				append(&properties, prop)
			}
			delete(props)
		}
	}

	tile.properties = properties[:]
	return tile, true
}

// Parse animation element
parse_animation :: proc(doc: ^xml.Document, element_id: xml.Element_ID) -> TiledAnimation {
	element := doc.elements[element_id]
	animation: TiledAnimation
	frames := make([dynamic]TiledAnimationFrame, context.allocator)

	for value in element.value {
		child_id, ok := value.(xml.Element_ID)
		if !ok {
			continue
		}
		child := doc.elements[child_id]
		if child.ident != "frame" {
			continue
		}

		frame: TiledAnimationFrame
		for attrib in child.attribs {
			switch attrib.key {
			case "tileid":
				frame.tileid, _ = strconv.parse_int(attrib.val)
			case "duration":
				frame.duration, _ = strconv.parse_int(attrib.val)
			}
		}
		append(&frames, frame)
	}

	animation.frames = frames[:]
	return animation
}

// Parse wangset element
parse_wangset :: proc(
	doc: ^xml.Document,
	element_id: xml.Element_ID,
	resolver: ^TiledResolver,
) -> TiledWangset {
	element := doc.elements[element_id]
	wangset: TiledWangset

	for attrib in element.attribs {
		switch attrib.key {
		case "name":
			wangset.name = strings.clone(attrib.val)
		case "class":
			wangset.class = strings.clone(attrib.val)
		case "type":
			wangset.type = strings.clone(attrib.val)
		case "tile":
			wangset.tile, _ = strconv.parse_int(attrib.val)
		}
	}

	colors := make([dynamic]TiledWangColor, context.allocator)
	wangtiles := make([dynamic]TiledWangTile, context.allocator)
	properties := make([dynamic]TiledProperty, context.allocator)

	for value in element.value {
		child_id, ok := value.(xml.Element_ID)
		if !ok {
			continue
		}
		child := doc.elements[child_id]

		switch child.ident {
		case "wangcolor":
			color: TiledWangColor
			for attrib in child.attribs {
				switch attrib.key {
				case "name":
					color.name = strings.clone(attrib.val)
				case "class":
					color.class = strings.clone(attrib.val)
				case "type":
					color.type = strings.clone(attrib.val)
				case "tile":
					color.tile, _ = strconv.parse_int(attrib.val)
				case "probability":
					color.probability, _ = strconv.parse_int(attrib.val)
				}
			}
			append(&colors, color)
		case "wangtile":
			wangtile: TiledWangTile
			for attrib in child.attribs {
				switch attrib.key {
				case "tileid":
					wangtile.tileid, _ = strconv.parse_int(attrib.val)
				case "wangid":
					wangtile.wangid = strings.clone(attrib.val)
				}
			}
			append(&wangtiles, wangtile)
		case "properties":
			props := parse_properties(doc, child_id, resolver)
			for prop in props {
				append(&properties, prop)
			}
			delete(props)
		}
	}

	wangset.colors = colors[:]
	wangset.wangtiles = wangtiles[:]
	wangset.properties = properties[:]

	return wangset
}

// Parse layer element
parse_layer :: proc(
	doc: ^xml.Document,
	element_id: xml.Element_ID,
	resolver: ^TiledResolver,
) -> (
	TiledLayer,
	bool,
) {
	element := doc.elements[element_id]
	layer: TiledLayer
	layer.visible = true
	layer.opacity = 1.0

	for attrib in element.attribs {
		switch attrib.key {
		case "id":
			layer.id, _ = strconv.parse_int(attrib.val)
		case "name":
			layer.name = strings.clone(attrib.val)
		case "class":
			layer.class = strings.clone(attrib.val)
		case "x":
			layer.x, _ = strconv.parse_int(attrib.val)
		case "y":
			layer.y, _ = strconv.parse_int(attrib.val)
		case "width":
			layer.width, _ = strconv.parse_int(attrib.val)
		case "height":
			layer.height, _ = strconv.parse_int(attrib.val)
		case "opacity":
			layer.opacity, _ = strconv.parse_f32(attrib.val)
		case "visible":
			layer.visible = attrib.val == "1"
		case "tintcolor":
			layer.tintcolor = strings.clone(attrib.val)
		case "offsetx":
			layer.offsetx, _ = strconv.parse_int(attrib.val)
		case "offsety":
			layer.offsety, _ = strconv.parse_int(attrib.val)
		case "parallaxx":
			layer.parallaxx, _ = strconv.parse_int(attrib.val)
		case "parallaxy":
			layer.parallaxy, _ = strconv.parse_int(attrib.val)
		}
	}

	chunks := make([dynamic]TiledChunk, context.allocator)
	properties := make([dynamic]TiledProperty, context.allocator)

	for value in element.value {
		child_id, ok := value.(xml.Element_ID)
		if !ok {
			continue
		}
		child := doc.elements[child_id]

		switch child.ident {
		case "data":
			layer.data = parse_layer_data(doc, child_id)
		case "chunk":
			chunk := parse_chunk(doc, child_id)
			append(&chunks, chunk)
		case "properties":
			props := parse_properties(doc, child_id, resolver)
			for prop in props {
				append(&properties, prop)
			}
			delete(props)
		}
	}

	layer.chunks = chunks[:]
	layer.properties = properties[:]

	return layer, true
}

// Parse layer data element
parse_layer_data :: proc(doc: ^xml.Document, element_id: xml.Element_ID) -> TiledLayerData {
	element := doc.elements[element_id]
	data: TiledLayerData

	for attrib in element.attribs {
		switch attrib.key {
		case "encoding":
			data.encoding = strings.clone(attrib.val)
		case "compression":
			data.compression = strings.clone(attrib.val)
		}
	}

	// Get the text content if present
	if len(element.value) > 0 {
		// The content is stored as text in the XML
		// For base64 encoded data, we'd need to decode it
		// For now, store as string
		if text, ok := element.value[0].(string); ok {
			data.content = strings.clone(strings.trim_space(text))
		}
	}

	return data
}

// Parse chunk element
parse_chunk :: proc(doc: ^xml.Document, element_id: xml.Element_ID) -> TiledChunk {
	element := doc.elements[element_id]
	chunk: TiledChunk

	for attrib in element.attribs {
		switch attrib.key {
		case "x":
			chunk.x, _ = strconv.parse_int(attrib.val)
		case "y":
			chunk.y, _ = strconv.parse_int(attrib.val)
		case "width":
			chunk.width, _ = strconv.parse_int(attrib.val)
		case "height":
			chunk.height, _ = strconv.parse_int(attrib.val)
		}
	}

	// Parse chunk content similar to layer data
	if len(element.value) > 0 {
		if text, ok := element.value[0].(string); ok {
			chunk.content = strings.clone(strings.trim_space(text))
		}
	}

	return chunk
}

// Parse object group element
parse_object_group :: proc(
	doc: ^xml.Document,
	element_id: xml.Element_ID,
	resolver: ^TiledResolver,
) -> (
	TiledObjectGroup,
	bool,
) {
	element := doc.elements[element_id]
	group: TiledObjectGroup
	group.visible = true
	group.opacity = 1.0

	for attrib in element.attribs {
		switch attrib.key {
		case "id":
			group.id, _ = strconv.parse_int(attrib.val)
		case "name":
			group.name = strings.clone(attrib.val)
		case "class":
			group.class = strings.clone(attrib.val)
		case "color":
			group.color = strings.clone(attrib.val)
		case "x":
			group.x, _ = strconv.parse_int(attrib.val)
		case "y":
			group.y, _ = strconv.parse_int(attrib.val)
		case "width":
			group.width, _ = strconv.parse_int(attrib.val)
		case "height":
			group.height, _ = strconv.parse_int(attrib.val)
		case "opacity":
			group.opacity, _ = strconv.parse_f32(attrib.val)
		case "visible":
			group.visible = attrib.val == "1"
		case "tintcolor":
			group.tintcolor = strings.clone(attrib.val)
		case "offsetx":
			group.offsetx, _ = strconv.parse_int(attrib.val)
		case "offsety":
			group.offsety, _ = strconv.parse_int(attrib.val)
		case "parallaxx":
			group.parallaxx, _ = strconv.parse_int(attrib.val)
		case "parallaxy":
			group.parallaxy, _ = strconv.parse_int(attrib.val)
		case "draworder":
			group.draworder = strings.clone(attrib.val)
		}
	}

	objects := make([dynamic]TiledObject, context.allocator)
	group_properties := make([dynamic]TiledProperty, context.allocator)

	for value in element.value {
		child_id, ok := value.(xml.Element_ID)
		if !ok {
			continue
		}
		child := doc.elements[child_id]

		switch child.ident {
		case "object":
			obj := parse_object(doc, child_id, resolver)
			append(&objects, obj)
		case "properties":
			props := parse_properties(doc, child_id, resolver)
			for prop in props {
				append(&group_properties, prop)
			}
			delete(props)
		}
	}

	group.objects = objects[:]
	group.properties.properties = group_properties[:]

	return group, true
}

// Parse object element
parse_object :: proc(
	doc: ^xml.Document,
	element_id: xml.Element_ID,
	resolver: ^TiledResolver,
) -> TiledObject {
	element := doc.elements[element_id]
	obj: TiledObject
	obj.visible = true

	for attrib in element.attribs {
		switch attrib.key {
		case "id":
			obj.id, _ = strconv.parse_int(attrib.val)
		case "name":
			obj.name = strings.clone(attrib.val)
		case "type":
			obj.type = strings.clone(attrib.val)
		case "x":
			obj.x, _ = strconv.parse_int(attrib.val)
		case "y":
			obj.y, _ = strconv.parse_int(attrib.val)
		case "width":
			obj.width, _ = strconv.parse_int(attrib.val)
		case "height":
			obj.height, _ = strconv.parse_int(attrib.val)
		case "rotation":
			obj.rotation, _ = strconv.parse_int(attrib.val)
		case "gid":
			obj.gid, _ = strconv.parse_int(attrib.val)
		case "visible":
			obj.visible = attrib.val == "1"
		case "template":
			obj.template = strings.clone(attrib.val)
		}
	}

	properties := make([dynamic]TiledProperty, context.allocator)

	for value in element.value {
		child_id, ok := value.(xml.Element_ID)
		if !ok {
			continue
		}
		child := doc.elements[child_id]

		if child.ident == "properties" {
			props := parse_properties(doc, child_id, resolver)
			for prop in props {
				append(&properties, prop)
			}
			delete(props)
		}
	}

	obj.properties.properties = properties[:]

	return obj
}

// Parse group element
parse_group :: proc(
	doc: ^xml.Document,
	element_id: xml.Element_ID,
	resolver: ^TiledResolver,
) -> (
	TiledGroup,
	bool,
) {
	element := doc.elements[element_id]
	group: TiledGroup
	group.visible = true
	group.opacity = 1.0

	for attrib in element.attribs {
		switch attrib.key {
		case "id":
			group.id, _ = strconv.parse_int(attrib.val)
		case "name":
			group.name = strings.clone(attrib.val)
		case "class":
			group.class = strings.clone(attrib.val)
		case "offsetx":
			group.offsetx, _ = strconv.parse_int(attrib.val)
		case "offsety":
			group.offsety, _ = strconv.parse_int(attrib.val)
		case "parallaxx":
			group.parallaxx, _ = strconv.parse_int(attrib.val)
		case "parallaxy":
			group.parallaxy, _ = strconv.parse_int(attrib.val)
		case "opacity":
			group.opacity, _ = strconv.parse_f32(attrib.val)
		case "visible":
			group.visible = attrib.val == "1"
		case "tintcolor":
			group.tintcolor = strings.clone(attrib.val)
		}
	}

	properties := make([dynamic]TiledProperty, context.allocator)

	for value in element.value {
		child_id, ok := value.(xml.Element_ID)
		if !ok {
			continue
		}
		child := doc.elements[child_id]

		if child.ident == "properties" {
			props := parse_properties(doc, child_id, resolver)
			for prop in props {
				append(&properties, prop)
			}
			delete(props)
		}
	}

	group.properties.properties = properties[:]

	return group, true
}
