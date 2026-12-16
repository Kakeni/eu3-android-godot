extends RefCounted
## Original scenario. Shared vertex indices make province borders meet exactly.

const SIZE := Vector2(760, 480)
const COUNTRIES := {
	"AL": {"name":"Almara", "color":"c49065", "seat":"lumbre", "ruler":"Elena I", "government":"Monarquía"},
	"VR": {"name":"Verdal", "color":"86ad87", "seat":"silva", "ruler":"Martín II", "government":"Monarquía"},
	"CL": {"name":"Caldera", "color":"b7a0bc", "seat":"vela", "ruler":"Inés de Vela", "government":"República"},
}
const VERTICES := [
	Vector2(70,196), Vector2(96,158), Vector2(104,120), Vector2(145,96),
	Vector2(162,108), Vector2(186,77), Vector2(214,82), Vector2(239,59),
	Vector2(265,76), Vector2(294,69), Vector2(312,96), Vector2(340,89),
	Vector2(365,110), Vector2(389,98), Vector2(420,116), Vector2(442,91),
	Vector2(474,101), Vector2(497,83), Vector2(526,101), Vector2(551,98),
	Vector2(569,128), Vector2(607,139), Vector2(635,173), Vector2(614,192),
	Vector2(638,207), Vector2(608,229), Vector2(571,232), Vector2(550,264),
	Vector2(520,254), Vector2(500,280), Vector2(468,273), Vector2(447,294),
	Vector2(413,281), Vector2(392,299), Vector2(357,283), Vector2(320,310),
	Vector2(289,299), Vector2(271,320), Vector2(244,311), Vector2(220,331),
	Vector2(201,309), Vector2(177,310), Vector2(162,277), Vector2(128,272),
	Vector2(115,253), Vector2(83,248), Vector2(98,222), Vector2(77,216),
	Vector2(185,183), Vector2(227,174), Vector2(273,193), Vector2(324,168),
	Vector2(375,182), Vector2(428,168), Vector2(480,185), Vector2(546,172),
	Vector2(521,301), Vector2(552,282), Vector2(576,292), Vector2(609,275),
	Vector2(641,291), Vector2(629,307), Vector2(664,322), Vector2(689,353),
	Vector2(661,373), Vector2(625,370), Vector2(606,395), Vector2(576,382),
	Vector2(552,393), Vector2(533,367), Vector2(502,349), Vector2(514,327),
	Vector2(590,336)
]
# name, owner, annual tax base, terrain, map label position, contour
const LAND := {
	"poniente":["Poniente","AL",5,"Costa",Vector2(152,145),[0,1,2,3,4,5,6,49,48,47]],
	"lumbre":["Lumbre","AL",8,"Llanura",Vector2(261,122),[6,7,8,9,10,11,51,50,49]],
	"olmeda":["Olmeda","AL",4,"Bosque",Vector2(174,245),[47,48,49,50,38,39,40,41,42,43,44,45,46]],
	"paso":["El Paso","AL",3,"Sierra",Vector2(308,238),[50,51,52,34,35,36,37,38]],
	"silva":["Silva","VR",7,"Bosque",Vector2(389,142),[11,12,13,14,15,53,52,51]],
	"brezal":["Brezal","VR",5,"Sierra",Vector2(503,138),[15,16,17,18,19,20,55,54,53]],
	"valle":["Valle Hondo","VR",6,"Llanura",Vector2(425,232),[52,53,54,30,31,32,33,34]],
	"faro":["Cabo Faro","VR",4,"Costa",Vector2(555,208),[20,21,22,23,24,25,26,27,28,29,30,54,55]],
	"vela":["Vela","CL",8,"Costa",Vector2(557,338),[56,57,58,59,72,67,68,69,70,71]],
	"nacar":["Nácar","CL",5,"Llanura",Vector2(632,340),[59,60,61,62,63,64,65,66,67,72]]
}
const SEAS := {"norte":"Mar Boreal", "sur":"Mar de las Velas"}

static func polygon(id: String) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in LAND[id][5]:
		points.append(VERTICES[index])
	return points

static func province_at(point: Vector2) -> String:
	if not Rect2(Vector2.ZERO, SIZE).has_point(point):
		return ""
	for id: String in LAND:
		if Geometry2D.is_point_in_polygon(point, polygon(id)):
			return id
	return "norte" if point.y < 202 else "sur"
