class_name MotionDatabase
extends RefCounted
## Baked animation database used by the motion matching search.
##
## The bake samples every source clip at a fixed rate and stores, per frame:
##   * feature bone positions relative to the hips, expressed in the clip travel
##     frame (the clip body yaw is removed so clips of all 8 directions share a
##     frame),
##   * the same positions' velocities,
##   * the hips offset relative to the rest pose,
##   * the future trajectory of the character read from the matching [RM] clip,
##   * foot contact weights, cycle phase and hips yaw offset,
##   * and the complete local pose (bone rotations + hips deviation) used for
##     playback, so no AnimationPlayer is needed at runtime. The hips are
##     stored as a deviation from the clip rest pose, not as an absolute
##     position: that is what makes the pose portable between rigs.
##
## Flat arrays keep the search cache friendly: a candidate costs a couple of
## contiguous reads instead of touching an Array of objects.

const MAGIC := 0x4D4D4442 # "MMDB"
## 4 added the clip roles (jump cycle, wall climb, hang).
const VERSION := 4

var rig_signature := ""
var bake_fps := 30.0
var traj_interval := 0.11
var traj_count := 0

## Feature bones (humanoid names), in column order of the pose arrays.
var bone_names: PackedStringArray = PackedStringArray()
## Skeleton bones whose local rotation is baked, in column order of rotations.
var anim_bones: PackedStringArray = PackedStringArray()

var clip_names: PackedStringArray = PackedStringArray()
var clip_paths: PackedStringArray = PackedStringArray()
var clip_start: PackedInt32Array = PackedInt32Array()
var clip_frame_count: PackedInt32Array = PackedInt32Array()
var clip_length: PackedFloat32Array = PackedFloat32Array()
var clip_base_yaw: PackedFloat32Array = PackedFloat32Array()
var clip_natural_speed: PackedFloat32Array = PackedFloat32Array()
var clip_loops: PackedByteArray = PackedByteArray()
var clip_categories: PackedStringArray = PackedStringArray()
## State a clip is played by (`jump_full`, `jump_run`, `climb`, `hang`, ...),
## empty for a locomotion clip the matching can select.
var clip_roles: PackedStringArray = PackedStringArray()

var pose_positions: PackedVector3Array = PackedVector3Array()
var pose_velocities: PackedVector3Array = PackedVector3Array()
var hip_offsets: PackedVector3Array = PackedVector3Array()
var traj_positions: PackedVector3Array = PackedVector3Array()
var foot_contacts: PackedFloat32Array = PackedFloat32Array()
var phases: PackedFloat32Array = PackedFloat32Array()

## Playback pose, four floats (x, y, z, w) per animation bone per frame.
var rotations: PackedFloat32Array = PackedFloat32Array()
## Hips local position deviation from the clip rest pose, per frame.
var hips_positions: PackedVector3Array = PackedVector3Array()

var total_frames: int = 0
var bone_count: int = 0
var anim_bone_count: int = 0


func clip_count() -> int:
	return clip_names.size()


func add_clip(entry: Dictionary) -> void:
	clip_names.append(String(entry.name))
	clip_paths.append(String(entry.path))
	clip_start.append(total_frames)
	clip_frame_count.append(int(entry.frames))
	clip_length.append(float(entry.length))
	clip_base_yaw.append(float(entry.base_yaw))
	clip_natural_speed.append(float(entry.natural_speed))
	clip_loops.append(1 if bool(entry.loop) else 0)
	clip_categories.append(String(entry.category))
	clip_roles.append(String(entry.get("role", "")))


## Clip containing a global (flat) frame index.
func clip_index_of_frame(frame: int) -> int:
	var lo := 0
	var hi := clip_names.size() - 1
	if hi < 0:
		return -1
	frame = clampi(frame, 0, total_frames - 1)
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if clip_start[mid] <= frame:
			lo = mid
		else:
			hi = mid - 1
	return lo


func clip_local_frame(frame: int) -> int:
	var clip := clip_index_of_frame(frame)
	if clip < 0:
		return 0
	return frame - clip_start[clip]


## Frame index inside a clip for a playback time, loop aware.
func local_frame_position(clip: int, time: float) -> float:
	if clip < 0 or clip >= clip_names.size():
		return 0.0
	var count := clip_frame_count[clip]
	if count <= 1:
		return 0.0
	var length := maxf(clip_length[clip], 0.0001)
	if clip_loops[clip] != 0:
		return fposmod(time / length, 1.0) * float(count)
	return clampf(time / length, 0.0, 1.0) * float(count - 1)


func global_frame_at_time(clip: int, time: float) -> int:
	var pos := int(round(local_frame_position(clip, time)))
	pos = clampi(pos, 0, clip_frame_count[clip] - 1)
	return clip_start[clip] + pos


func bone_column(bone: String) -> int:
	return bone_names.find(bone)


func clip_index_by_name(needle: String) -> int:
	var target := needle.to_lower()
	for i in clip_names.size():
		if clip_names[i].to_lower().contains(target):
			return i
	return -1


func clip_index_by_role(role: String) -> int:
	if role == "":
		return -1
	for i in clip_roles.size():
		if clip_roles[i] == role:
			return i
	return -1


func clip_indices_by_category(category: String) -> PackedInt32Array:
	var result := PackedInt32Array()
	for i in clip_categories.size():
		if clip_categories[i] == category:
			result.append(i)
	return result


func contacts_at_frame(frame: int) -> Vector2:
	if frame < 0 or frame >= total_frames:
		return Vector2.ZERO
	return Vector2(foot_contacts[frame * 2], foot_contacts[frame * 2 + 1])


func phase_at_frame(frame: int) -> float:
	if frame < 0 or frame >= total_frames:
		return 0.0
	return phases[frame]


## Pose arrays are interleaved by frame then bone; this is the flat offset.
func pose_offset(frame: int) -> int:
	return frame * bone_count


func trajectory_offset(frame: int) -> int:
	return frame * traj_count


func save_to(path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("[MotionDatabase] cannot write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return FileAccess.get_open_error()
	file.store_32(MAGIC)
	file.store_32(VERSION)
	file.store_var(rig_signature)
	file.store_var(bake_fps)
	file.store_var(traj_interval)
	file.store_var(traj_count)
	file.store_var(bone_names)
	file.store_var(anim_bones)
	file.store_var(clip_names)
	file.store_var(clip_paths)
	file.store_var(clip_start)
	file.store_var(clip_frame_count)
	file.store_var(clip_length)
	file.store_var(clip_base_yaw)
	file.store_var(clip_natural_speed)
	file.store_var(clip_loops)
	file.store_var(clip_categories)
	file.store_var(clip_roles)
	file.store_var(pose_positions)
	file.store_var(pose_velocities)
	file.store_var(hip_offsets)
	file.store_var(traj_positions)
	file.store_var(foot_contacts)
	file.store_var(phases)
	file.store_var(rotations)
	file.store_var(hips_positions)
	file.store_var(total_frames)
	file.store_var(bone_count)
	file.store_var(anim_bone_count)
	file.close()
	return OK


static func load_from(path: String) -> MotionDatabase:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("[MotionDatabase] cannot read %s" % path)
		return null
	var magic := file.get_32()
	var version := file.get_32()
	if magic != MAGIC or version != VERSION:
		push_error("[MotionDatabase] %s has an unexpected header, re-bake the database" % path)
		return null
	var db := MotionDatabase.new()
	db.rig_signature = String(file.get_var())
	db.bake_fps = float(file.get_var())
	db.traj_interval = float(file.get_var())
	db.traj_count = int(file.get_var())
	db.bone_names = file.get_var()
	db.anim_bones = file.get_var()
	db.clip_names = file.get_var()
	db.clip_paths = file.get_var()
	db.clip_start = file.get_var()
	db.clip_frame_count = file.get_var()
	db.clip_length = file.get_var()
	db.clip_base_yaw = file.get_var()
	db.clip_natural_speed = file.get_var()
	db.clip_loops = file.get_var()
	db.clip_categories = file.get_var()
	db.clip_roles = file.get_var()
	db.pose_positions = file.get_var()
	db.pose_velocities = file.get_var()
	db.hip_offsets = file.get_var()
	db.traj_positions = file.get_var()
	db.foot_contacts = file.get_var()
	db.phases = file.get_var()
	db.rotations = file.get_var()
	db.hips_positions = file.get_var()
	db.total_frames = int(file.get_var())
	db.bone_count = int(file.get_var())
	db.anim_bone_count = int(file.get_var())
	file.close()
	return db


func describe() -> String:
	return "%d clips / %d frames / %d feature bones / %d animated bones" % [
		clip_count(), total_frames, bone_count, anim_bone_count,
	]
