shader_type spatial;
// Fell der Tiere: halber Distanznebel wie animal.gdshader
render_mode cull_disabled;
global uniform vec4 animal_fog;
#define ANIMAL
#include "res://shaders/fur.gdshaderinc"
