extends MultiMeshInstance3D

# Godot adaptation of the segmented blade in Roystan’s Grass Shader.
# https://roystan.net/articles/grass-shader/
const COLUMNS = 13
const ROWS = 15
const BLADE_SCALE = 1.5
const MAX_HEIGHT = 0.17 * BLADE_SCALE
const BLADE_SHADER = preload("res://scripts/shaders/map_grass_blade.gdshader")

# Blades go into the batch in this scattered order, so drawing only the first
# ones thins the whole field evenly instead of emptying its far end.
static func scatter_stride(count):
	var stride=maxi(1,roundi(count*.618))
	while count>1 and gcd(stride,count)!=1: stride+=1
	return stride

static func gcd(a,b):
	return a if b==0 else gcd(b,a%b)

# Three tapering sections share vertices so they bend as one ribbon.
static func blade_mesh() -> ArrayMesh:
	var points=PackedVector3Array()
	var uvs=PackedVector2Array()
	var indices=PackedInt32Array()
	for section in 3:
		var t=section/3.0
		var half_width=0.5*(1.0-t)
		points.append(Vector3(-half_width,t,0))
		points.append(Vector3(half_width,t,0))
		uvs.append(Vector2(0,t))
		uvs.append(Vector2(1,t))
		var i=section*2
		indices.append_array(PackedInt32Array([i,i+1,i+2]))
		if section<2: indices.append_array(PackedInt32Array([i+1,i+3,i+2]))
	points.append(Vector3.UP)
	uvs.append(Vector2(0.5,1))
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_TEX_UV]=uvs
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func plant(tiles: Array, tile_depth: float, board_seed: int, material: ShaderMaterial):
	var batch=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=blade_mesh()
	batch.instance_count=tiles.size()*COLUMNS*ROWS
	var rng=RandomNumberGenerator.new()
	var placed=0
	var stride=scatter_stride(batch.instance_count)
	for p in tiles:
		rng.seed=hash(Vector3i(p.x,p.y,board_seed))
		for row in ROWS:
			for column in COLUMNS:
				var x=((column+rng.randf())/COLUMNS-0.5)*0.93
				var z=((row+rng.randf())/ROWS-0.5)*0.93
				var root=Vector3(p.x+x,-0.003,(p.y+z)*tile_depth)
				var width=rng.randf_range(0.041,0.069)*BLADE_SCALE
				var height=rng.randf_range(0.115*BLADE_SCALE,MAX_HEIGHT)
				var axes=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(width,height,width))
				var index=placed*stride%batch.instance_count
				batch.set_instance_transform(index,Transform3D(axes,root))
				batch.set_instance_custom_data(index,Color(rng.randf(),rng.randf(),rng.randf(),1))
				placed+=1
	multimesh=batch
	material_override=material
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Include the maximum sideways tip displacement from bend and wind.
	extra_cull_margin=1.25*MAX_HEIGHT
