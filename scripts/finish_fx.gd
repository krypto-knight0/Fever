extends "res://scripts/paint.gd"

# Full-size effects stay separate from the fading controls. Their positions
# follow the same normalized animation clock as the 3D stage.
func _draw():
	var arcade=get_parent()
	if not arcade or arcade.result<0: return
	var u=arcade.finish_progress()
	if u<=0 or u>=1: return
	arcade.active.draw_flourish(self,u)
