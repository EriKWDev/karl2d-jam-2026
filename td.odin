package td

import "core:fmt"
import "core:math"
import "core:math/linalg"
import "core:math/rand"
import "core:time"
import k1 "karl2d"

textures: Textures
sounds: Sounds

init :: proc() {
	k1.init(1280, 720, "Erik's 'Laser Boom Bam'", options = {window_mode = .Windowed_Resizable})
	// k1.init(1280, 720, "Erik's Tower Defence", options = {window_mode = .Borderless_Fullscreen})
	load_all_global_assets()

	k1.set_audio_stream_loop(sounds.music_0, true)
	k1.play_audio_stream(sounds.music_0)
	k1.set_audio_stream_volume(sounds.music_0, 0.9)
}


placer_rotation: f32 = 0.0
placer_rotation_target: f32 = 0.0

round_start_time: time.Time
round_started := false

round := 0
round_initiated := false

peak_damage: f32 = 0.0
live_damage: f32 = 0.0

prev_hurt_time: time.Time = time.now()

initiate_round :: proc() {
	round_initiated = true

	fmt.println("Starting round ", round)

	if round == 0 {
		k1.play_sound(k1.create_sound_from_audio_buffer(sounds.round_1))
	}
	if round == 1 {
		k1.play_sound(k1.create_sound_from_audio_buffer(sounds.round_2))
	}
	if round == 2 {
		k1.play_sound(k1.create_sound_from_audio_buffer(sounds.round_3))
	}
	if round == 3 {
		k1.play_sound(k1.create_sound_from_audio_buffer(sounds.victory_0))
	}

	enemy := Entity{}
	enemy.is_enemy = true
	enemy.has_health = true
	enemy.health = 100.0
	enemy.position = k1.get_screen_size() * 0.4
	enemy.sprite = textures.enemy_C
	enemy.enemy_movement = .FlyAround

	if round == 0 {
		enemy.sprite = textures.meteor_small
		enemy.enemy_movement = .Cirlce
		enemy.extra_scale = 1.0
	}

	enemy.spawn_time = time.now()
	enemy.prev_position = enemy.position

	if round == 0 {
		clear(&level.enemies)
		append(&level.enemies, enemy)
	}
	if round == 1 {
		clear(&level.enemies)
		enemy.health *= 1.5
		for i in 0 ..= 5 {
			e := enemy
			r := f32(k1.get_screen_height()) * 0.3
			e.position = enemy.position + {rand.float32_range(-r, r), rand.float32_range(-r, r)}
			append(&level.enemies, e)
		}
	}
	if round == 2 {
		clear(&level.enemies)
		enemy.health *= 2.0
		for i in 0 ..= 10 {
			e := enemy
			r := f32(k1.get_screen_height()) * 0.45
			e.position = enemy.position + {rand.float32_range(-r, r), rand.float32_range(-r, r)}
			append(&level.enemies, e)
		}
	}
}

round_over :: proc() {
	for &laser in level.lasers {
		laser.dead = true
		laser.death_time = time.now()
	}
	for &rocket in level.rockets {
		rocket.dead = true
		rocket.death_time = time.now()
	}
	for &enemy in level.enemies {
		enemy.dead = true
		enemy.death_time = time.now()
	}
}

start_round :: proc() {
	round_start_time = time.now()
	round_started = true
	round_initiated = false
}

rotation_to_direction :: proc(r: f32) -> k1.Vec2 {
	a := r + math.PI / 2
	return -{math.cos(a), math.sin(a)}
}

placer_direction :: proc() -> k1.Vec2 {
	return rotation_to_direction(placer_rotation)
}

Level :: struct {
	lasers:           [dynamic]Entity,
	enemies:          [dynamic]Entity,
	pointer_thingies: [dynamic]Entity,
	rockets:          [dynamic]Entity,
}


EntityFlags :: bit_field u16 {
	inited:           bool | 1,
	dead:             bool | 1,
	is_pointer_thing: bool | 1,
	is_laser:         bool | 1,
	is_enemy:         bool | 1,
	is_rocket:        bool | 1,
	has_health:       bool | 1,
	played_explosion: bool | 1,
	played_laser:     bool | 1,
	can_be_hurt:      bool | 1,
}

Entity :: struct {
	using flags:       EntityFlags,
	position:          k1.Vec2,
	seed:              f32,
	spawn_position:    k1.Vec2,
	prev_position:     k1.Vec2,
	rotation:          f32,
	sprite:            k1.Texture,
	spawn_time:        time.Time,
	initial_explosion: k1.Sound,
	laser:             k1.Sound,
	lifetime:          time.Duration,
	health:            f32,
	hurt_time:         time.Time,
	enemy_movement:    Enemy_Movement,
	death_time:        time.Time,
	extra_scale:       f32, // s = s * (1.0 + extra_scale)
}

Enemy_Movement :: enum {
	Cirlce,
	FlyAround,
}

level_0: []k1.Vec2 = {{0, 0}, {1, 0}, {1, 1}, {0, 1}}

level: Level

recent_explosions: [dynamic]time.Time


extra := k1.Vec2{}
extra_target := k1.Vec2{}

MAX_ROUND := 4

step :: proc() -> bool {
	if !k1.update() {
		return false
	}

	music := sounds.music_0
	k1.set_audio_stream_volume(music, 1.0)
	k1.update_audio_stream(music)


	// k1.set_audio_stream_pitch(music, snd_pitch)
	// k1.set_audio_stream_pan(music, snd_pan)
	// k1.set_audio_stream_volume(music, snd_volume)

	extra_target = {}
	for i in 1 ..= len(recent_explosions) {
		j := len(recent_explosions) - i
		r := recent_explosions[j]

		delta := time.diff(time.now(), r)

		d := f32(time.duration_seconds(delta))
		a := math.clamp(1.0 - math.pow(d / 0.5, 4.0), 0.0, 1.0)

		random_dir := k1.Vec2{rand.float32_range(-1.0, 1.0), rand.float32_range(-1.0, 1.0)}
		extra_target += a * 10.0 * random_dir * a

		if d > 2.0 {
			unordered_remove(&recent_explosions, j)
		}
	}

	extra = math.lerp(extra, extra_target, 30.0 * k1.get_frame_time())

	camera := k1.Camera {
		zoom   = k1.get_window_scale(),
		offset = extra,
	}
	k1.set_camera(camera)


	k1.clear(k1.Color{41, 55, 64, 255})

	if round > MAX_ROUND || (round == 0 && round_started == false) {
		k1.draw_text(
			"Click or space to start!",
			k1.get_screen_size() * 0.5 - k1.Vec2{100.0, 0.0},
			48,
			k1.WHITE,
		)
	}

	// We use the current time to spin and move the texture.
	t := k1.get_time()

	pos_x := f32(math.cos(t) * 200)
	pos_y := f32(math.sin(t) * 100)

	rot := f32(t * 1.5)

	scroll_speed := f32(0.1)
	scroll_delta := f32(0.0)

	d := k1.get_mouse_wheel_delta()

	if k1.key_is_held(.Down) || k1.key_is_held(.S) || k1.key_is_held(.A) || k1.key_is_held(.Left) {
		d -= 1.0
	}
	if k1.key_is_held(.Up) || k1.key_is_held(.W) || k1.key_is_held(.D) || k1.key_is_held(.Right) {
		d += 1.0
	}

	if d > 0.0 {
		scroll_delta += scroll_speed
	}
	if d < 0.0 {
		scroll_delta -= scroll_speed
	}
	placer_rotation_target += scroll_delta
	placer_rotation = math.lerp(
		placer_rotation,
		placer_rotation_target,
		10.0 * k1.get_frame_time(),
	)

	action_went_down := k1.mouse_button_went_down(.Left) || k1.mouse_button_went_down(.Right)
	action_went_down |= k1.key_went_down(.Space)
	action_went_down |= k1.key_went_down(.Enter)

	if round > MAX_ROUND && action_went_down {
		sound := k1.create_sound_from_audio_buffer(sounds.attack_0)
		k1.set_sound_pitch(sound, rand.float32_range(0.3, 1.0))
		k1.play_sound(sound)
		round_over()
		round = 0
		start_round()
	}

	if !round_started {
		if action_went_down {
			start_round()
		}
	} else if round_initiated {
		if action_went_down {
			click := k1.create_sound_from_audio_buffer(sounds.click_0)
			k1.set_sound_pitch(click, rand.float32_range(0.5, 1.8))
			k1.set_sound_volume(click, rand.float32_range(0.2, 0.3))
			k1.play_sound(click)

			laser_thing := Entity{}
			laser_thing.position = k1.get_mouse_position()
			laser_thing.spawn_time = time.now()
			// laser_thing.sprite = textures.ship_A
			laser_thing.sprite = textures.ship_H
			laser_thing.is_laser = true
			laser_thing.rotation = placer_rotation
			laser_thing.lifetime = time.Second * 8

			charge := k1.create_sound_from_audio_buffer(sounds.laser_charge_up)
			k1.set_sound_volume(charge, 0.4)
			k1.set_sound_pitch(charge, rand.float32_range(0.8, 1.2))

			k1.play_sound(charge)

			append(&level.lasers, laser_thing)

			pointer_thing := Entity{}
			pointer_thing.position = k1.get_mouse_position()
			pointer_thing.is_pointer_thing = true
			pointer_thing.spawn_time = time.now()
			pointer_thing.lifetime = time.Second * 5
			append(&level.pointer_thingies, pointer_thing)
		}
	}

	dur_since_round_started := time.diff(round_start_time, time.now())
	seconds_since_round_started := f32(time.duration_seconds(dur_since_round_started))

	if round_started {
		if !round_initiated {
			d: f32 = 1.5
			if round == 0 {
				d = 0.5
			}
			if seconds_since_round_started > d {
				initiate_round()
			}
		}
	}

	entity_containers: []^[dynamic]Entity = {
		&level.pointer_thingies,
		&level.lasers,
		&level.rockets,
		&level.enemies,
	}
	entity_container_names: []string = {"pointer_thingies", "lasers", "rockets", "enemies"}

	round_just_reset := false
	if round_started && round_initiated {
		if len(level.enemies) == 0 {
			round += 1
			round_started = false
			start_round()
			round_just_reset = true
		}
	}

	tot_health_first := f32(0.0)
	for &enemy in level.enemies {
		tot_health_first += enemy.health
	}

	num_hurt := 0
	removed_last_enemy := false

	name_i := 0
	for entities in entity_containers {
		// fmt.println("looping over all ", entity_container_names[name_i])
		// fmt.println("num entities: ", len(entities))
		name_i += 1

		m := len(entities)
		for j in 1 ..= m {
			i := m - j
			entity := &entities[i]
			die := false

			if !entity.inited {
				entity.inited = true
				entity.spawn_position = entity.position
				entity.prev_position = entity.position - k1.Vec2{1.0, 1.0}
				entity.seed = rand.float32_range(0.0, 1.0)
			}

			life := time.diff(entity.spawn_time, time.now())
			lt := f32(time.duration_seconds(life))
			s := f32(1.0)

			if entity.is_pointer_thing {
				s = math.clamp(lt / 0.2, 0.0, 1.0)
				k1.draw_circle_outline(entity.position, s * 40.0, (1.0 - s) * 3.0, k1.WHITE, 32)
			}

			if entity.is_laser {
				if !entity.played_explosion {
					if lt >= 1.0 {
						entity.played_explosion = true
						explode := k1.create_sound_from_audio_buffer(sounds.explode_0)
						k1.set_sound_volume(explode, 0.3)
						k1.set_sound_pitch(explode, rand.float32_range(0.9, 1.3))
						entity.initial_explosion = explode
						k1.play_sound(explode)
					}
				}
				if !entity.played_laser {
					if lt >= 1.4 {
						append(&recent_explosions, time.now())

						entity.played_laser = true
						laser := k1.create_sound_from_audio_buffer(sounds.laser_0)
						values: []f32 = {0.3, 0.4, 0.45}
						k1.set_sound_pitch(laser, rand.choice(values))
						k1.set_sound_loop(laser, true)
						k1.play_sound(laser)
						entity.laser = laser
					}
				}

				if entity.played_laser {
					it0 := math.clamp(math.pow(1.0 - (lt - 1.4), 3.0), 0.3, 1.0)
					it1 := math.clamp(1.0 - alpha_from_span(lt, 5.0, 7.8), 0.0, 1.0)
					k1.set_sound_volume(entity.laser, math.min(it0, it1))
				}

				s = math.lerp(f32(0.3), 1.0, math.pow(math.clamp((lt - 0.3) / 1.2, 0.0, 1.0), 7.0))
				s = math.max(s, math.clamp(0.0, 0.5, lt / 2.2))

				if lt >= 1.45 {
					t := math.clamp((lt - 1.45) / 1.455, 0.0, 1.0)
					w := 4.0 + math.sin(lt * 10.0) * 2.5

					if entity.dead {
						dd := f32(time.duration_seconds(time.diff(entity.death_time, time.now())))
						w *= math.clamp(1.0 - math.pow(dd / 0.5, 2.0), 0.0, 1.0)
					}

					// w = w * math.clamp((lt - 2.8) / 0.5, 1.0, 0.2)

					length := t * 6000.0

					a := entity.position
					b := a + rotation_to_direction(entity.rotation) * length

					k1.draw_line(a, b, w, k1.WHITE)

					if !entity.dead {

						for i in 1 ..= 4 {
							rocket := Entity{}
							rocket.lifetime = time.Second * 3
							rocket.is_rocket = true
							rocket.position = linalg.lerp(a, b, rand.float32_range(0.0, 1.0))
							rocket.sprite = textures.icon_crossSmall
							append(&level.rockets, rocket)
						}
					}
				}
			}

			if entity.is_rocket {
				for &enemy in level.enemies {
					if !enemy.can_be_hurt {
						continue
					}
					if linalg.distance(enemy.position, entity.position) < 50.0 {
						num_hurt += 1
						enemy.health -= 1.0
						enemy.hurt_time = time.now()
						die = true
						break
					}
				}
			}

			tint := k1.WHITE
			if entity.is_enemy {
				if lt > 0.5 {
					entity.can_be_hurt = true
				}

				if entity.can_be_hurt {
					for &laser in level.lasers {
						if !laser.played_laser {
							continue
						}

						a := laser.position
						b := a + rotation_to_direction(laser.rotation) * 6000.0
						if distance_to_line_segment(entity.position, a, b) < 5.0 {
							num_hurt += 1
							entity.health -= 0.1
							entity.hurt_time = time.now()
						}
					}
				}

				d := time.diff(entity.hurt_time, time.now())
				t := f32(time.duration_seconds(d))

				s *= math.lerp(f32(0.9), 1.0, math.clamp(math.pow(t / 0.2, 3.0), 0.0, 1.0))
				s += 0.3 * (0.5 * (1.0 + math.sin(5.0 * f32(k1.get_time()))))
				s *= math.clamp(lt / 0.5, 0.0, 1.0)

				base := k1.f32_color_from_color(k1.RED)
				hurt := k1.f32_color_from_color(k1.DARK_RED)

				col := linalg.lerp(hurt, base, math.clamp(t / 0.3, 0.0, 1.0))
				tint = color_from_color_f32(col)

				mt := f32(k1.get_time()) * (1.0 + entity.seed) + entity.seed * 1337.0

				target_position := entity.spawn_position

				switch entity.enemy_movement {
				case .Cirlce:
					target_position =
						entity.spawn_position + {math.cos(mt) * 200.0, math.sin(mt) * 200.0}

				case .FlyAround:
					center := entity.spawn_position

					r := f32(30.0)

					a := center + k1.Vec2{r, 0.0} + {math.cos(mt) * r, math.sin(mt) * r}
					b :=
						center +
						k1.Vec2{-r, 0.0} +
						{math.sin(mt + math.PI) * r, math.cos(mt + math.PI) * r}

					target_position = linalg.lerp(a, b, (0.5 * (1.0 + math.sin(0.3 * mt))))
				}

				entity.position = linalg.lerp(
					entity.position,
					target_position,
					k1.get_frame_time() * 20.0,
				)
			}

			if !entity.is_enemy && life > entity.lifetime {
				die = true
			}
			if entity.has_health && entity.health <= 0.0 {
				die = true
			}
			if die && !entity.dead {
				entity.dead = true
				entity.death_time = time.now()
			}

			remove := false

			if entity.dead {
				seconds_dead := f32(
					time.duration_seconds(time.diff(entity.death_time, time.now())),
				)
				death_time := f32(0.3)
				if entity.is_laser {
					death_time = 1.0
				}
				s = math.lerp(s, 0.0, math.clamp(seconds_dead / death_time, 0.0, 1.0))
				if seconds_dead > death_time {
					s = 0.0
					remove = true
				}
			}

			if entity.dead && entity.is_rocket {
				remove = true
			}

			s = s * (1.0 + entity.extra_scale)

			entity_src := k1.get_texture_rect(entity.sprite)
			entity_dest := k1.Rect {
				entity.position.x,
				entity.position.y,
				s * (entity_src.w / 2),
				s * (entity_src.h / 2),
			}

			k1.draw_texture_fit(
				entity.sprite,
				entity_src,
				entity_dest,
				origin = {entity_dest.w / 2, entity_dest.h / 2},
				rotation = entity.rotation,
				tint = tint,
			)

			if remove {
				if entity.is_enemy {
					if len(level.enemies) == 1 {
						removed_last_enemy = true
					}
				}
				if entity.is_laser {
					if entity.played_explosion {
						k1.stop_sound(entity.initial_explosion)
					}
					if entity.played_laser {
						k1.stop_sound(entity.laser)
					}
				}
				unordered_remove(entities, i)
			}
			entity.prev_position = entity.position
		}
	}


	tot_health_after := f32(0.0)
	for &enemy in level.enemies {
		tot_health_after += enemy.health
	}

	live_damage = math.lerp(live_damage, 0.0, k1.get_frame_time())
	health_diff := tot_health_first - tot_health_after

	if health_diff > live_damage {
		live_damage = health_diff
	}

	if health_diff > peak_damage {
		peak_damage = health_diff
		fmt.println("new peak damage: ", health_diff)
	}

	k1.set_cursor_visible(false)

	if time.duration_seconds(time.diff(prev_hurt_time, time.now())) > 0.15 {
		for i in 0 ..< math.min(4, num_hurt) {
			hurt := k1.create_sound_from_audio_buffer(rand.choice(sounds.hurt_sounds[:]))
			k1.set_sound_pitch(hurt, rand.float32_range(0.5, 1.4))
			k1.set_sound_volume(hurt, rand.float32_range(0.1, 0.4))
			k1.play_sound(hurt)
			prev_hurt_time = time.now()
		}
	}

	if removed_last_enemy {
		k1.play_sound(k1.create_sound_from_audio_buffer(sounds.round_over_0))
		round_over()
	}

	pointer := k1.get_mouse_position()
	pointer_src := k1.get_texture_rect(textures.star_tiny)
	pointer_dest := k1.Rect{pointer.x, pointer.y, pointer_src.w / 2, pointer_src.h / 2}
	k1.draw_texture_fit(
		textures.star_tiny,
		pointer_src,
		pointer_dest,
		origin = {pointer_dest.w / 2, pointer_dest.h / 2},
		rotation = placer_rotation,
	)

	if round_started {
		k1.draw_line(pointer, pointer + 100.0 * placer_direction(), 2.0, k1.WHITE)
	}

	enemy_texture := textures.meteor_small
	tex_src := k1.get_texture_rect(enemy_texture)

	s := 1.0 + (0.5 * (1.0 + math.sin(5.0 * f32(k1.get_time()))))

	tex_dest := k1.Rect{pos_x + 600, 450 + pos_y, tex_src.w * s, tex_src.h * s}
	// k1.draw_texture_fit(
	// 	enemy_texture,
	// 	tex_src,
	// 	tex_dest,
	// 	origin = {tex_dest.w / 2, tex_dest.h / 2},
	// 	rotation = rot,
	// 	tint = k1.RED,
	// )

	// dt := k1.get_frame_time()
	// msg1 := fmt.tprintf("Time since start: %.2f s", t)
	// msg2 := fmt.tprintf("Last frame time: %.3f ms (%.2f fps)", dt * 1000, dt == 0 ? 0 : 1 / dt)
	// msg2_width := k1.measure_text(msg2, 48).x

	// k1.color_alpha takes a pre-defined color and replaces the alpha (transparency).
	// k1.draw_rect({4, 95, msg2_width + 20, 162}, k1.color_alpha(k1.DARK_GRAY, 192))
	// k1.draw_text("Td test!", {15, 105}, 48, k1.LIGHT_RED)
	// k1.draw_text(msg1, {15, 153}, 48, k1.ORANGE)
	// k1.draw_text(msg2, {15, 201}, 48, k1.LIGHT_PURPLE)

	//
	// BOTTOM BAR
	//

	k1.set_camera(nil)
	screen_rect := k1.rect_from_pos_size({}, k1.get_screen_size())
	bottom_bar := k1.rect_cut_bottom(&screen_rect, 36, 0)
	k1.draw_rect(bottom_bar, k1.Color{31, 45, 54, 255})
	bottom_bar = k1.rect_shrink(bottom_bar, 4, 4)
	k1.draw_text(
		"How much damage can you do?",
		k1.rect_top_left(bottom_bar),
		bottom_bar.h,
		k1.WHITE,
	)
	k1.draw_text(
		"[ Click ] Shoot         [ Scroll ] Rotate",
		k1.rect_top_left(bottom_bar) + {0.0, -bottom_bar.h},
		0.5 * bottom_bar.h,
		k1.WHITE,
	)
	k1.draw_text(
		fmt.tprint("Peak damage: ", peak_damage),
		k1.rect_top_right(bottom_bar) - {300.0, 0.0},
		bottom_bar.h,
		k1.WHITE,
	)
	k1.draw_text(
		fmt.tprint("Live damage: ", live_damage),
		k1.rect_top_right(bottom_bar) - {300.0, bottom_bar.h + 10.0},
		bottom_bar.h,
		k1.WHITE,
	)

	k1.present()

	// The calls to `fmt.tprintf` above allocate using `context.temp_allocator`. Those allocations
	// are not needed for more than a frame, so they can be thrown away now.
	free_all(context.temp_allocator)

	return true
}


shutdown :: proc() {
	shutdown_textures()
	shutdown_sounds()
	k1.shutdown()
}

// This is not run by the web version, but it makes this program also work on non-web!
main :: proc() {
	init()
	for step() {}
	shutdown()
}


load_all_global_assets :: proc() {
	load_all_global_textures()
	load_all_global_sounds()
}

load_all_global_sounds :: proc() {
	sounds = Sounds {
		music_0         = k1.load_audio_stream_from_bytes(#load("./assets/sounds/music_0.ogg")),
		attack_0        = k1.load_audio_buffer_from_bytes(
			#load("./assets/sounds/lasers_gun_laser_gun_snd69635_s00.wav"),
		),
		click_0         = k1.load_audio_buffer_from_bytes(
			#load("./assets/sounds/user_interface_beep_button_click_plop_short_snd113031_s00.wav"),
		),
		laser_0         = k1.load_audio_buffer_from_bytes(
			#load("./assets/sounds/scifi_weapon_laser_beam_long_loop_snd72841_s00.wav"),
		),
		explode_0       = k1.load_audio_buffer_from_bytes(
			#load(
				"./assets/sounds/scifi_weapon_futuristic_mines_energy_explosion_variations_snd133258_s00.wav",
			),
		),
		laser_charge_up = k1.load_audio_buffer_from_bytes(
			#load(
				"./assets/sounds/designed_riser_charge_up_increasing_intensity_variations_01_snd121107_s00.wav",
			),
		),
		win_0           = k1.load_audio_buffer_from_bytes(
			#load(
				"./assets/sounds/user_interface_alert_retro_win_notification_video_game_snd138216_s00.wav",
			),
		),
		round_1         = k1.load_audio_buffer_from_bytes(
			#load(
				"./assets/sounds/voices_female_video_game_announcer_fps_round_1_fight_american_designed_snd149267_s00.wav",
			),
		),
		round_2         = k1.load_audio_buffer_from_bytes(
			#load(
				"./assets/sounds/voices_female_video_game_announcer_fps_round_1_fight_american_designed_snd149267_s01.wav",
			),
		),
		round_3         = k1.load_audio_buffer_from_bytes(
			#load(
				"./assets/sounds/voices_female_video_game_announcer_fps_round_1_fight_american_designed_snd149267_s02.wav",
			),
		),
		victory_0       = k1.load_audio_buffer_from_bytes(
			#load(
				"./assets/sounds/voices_female_video_game_announcer_fps_victory_american_designed_snd149264_s00.wav",
			),
		),
		round_over_0    = k1.load_audio_buffer_from_bytes(
			#load(
				"./assets/sounds/voices_female_video_game_announcer_fps_objective_captured_american_designed_snd149268_s01.wav",
			),
		),
	}

	append(
		&sounds.hurt_sounds,
		k1.load_audio_buffer_from_bytes(
			#load(
				"./assets/sounds/voices_female_type_02_damaged_combat_pain_short_video_game_05_snd85668_s00.wav",
			),
		),
	)
	append(
		&sounds.hurt_sounds,
		k1.load_audio_buffer_from_bytes(
			#load(
				"./assets/sounds/voices_female_type_02_damaged_combat_pain_short_video_game_05_snd85668_s01.wav",
			),
		),
	)
	append(
		&sounds.hurt_sounds,
		k1.load_audio_buffer_from_bytes(
			#load(
				"./assets/sounds/voices_female_type_02_damaged_combat_pain_short_video_game_05_snd85668_s03.wav",
			),
		),
	)
}

load_all_global_textures :: proc() {
	textures = Textures {
		effect_purple              = k1.load_texture_from_bytes(
			#load("./assets/textures/effect_purple.png"),
		),
		effect_yellow              = k1.load_texture_from_bytes(
			#load("./assets/textures/effect_yellow.png"),
		),
		enemy_A                    = k1.load_texture_from_bytes(
			#load("./assets/textures/enemy_A.png"),
		),
		enemy_B                    = k1.load_texture_from_bytes(
			#load("./assets/textures/enemy_B.png"),
		),
		enemy_C                    = k1.load_texture_from_bytes(
			#load("./assets/textures/enemy_C.png"),
		),
		enemy_D                    = k1.load_texture_from_bytes(
			#load("./assets/textures/enemy_D.png"),
		),
		enemy_E                    = k1.load_texture_from_bytes(
			#load("./assets/textures/enemy_E.png"),
		),
		icon_crossLarge            = k1.load_texture_from_bytes(
			#load("./assets/textures/icon_crossLarge.png"),
		),
		icon_crossSmall            = k1.load_texture_from_bytes(
			#load("./assets/textures/icon_crossSmall.png"),
		),
		icon_exclamationLarge      = k1.load_texture_from_bytes(
			#load("./assets/textures/icon_exclamationLarge.png"),
		),
		icon_exclamationSmall      = k1.load_texture_from_bytes(
			#load("./assets/textures/icon_exclamationSmall.png"),
		),
		icon_plusLarge             = k1.load_texture_from_bytes(
			#load("./assets/textures/icon_plusLarge.png"),
		),
		icon_plusSmall             = k1.load_texture_from_bytes(
			#load("./assets/textures/icon_plusSmall.png"),
		),
		meteor_detailedLarge       = k1.load_texture_from_bytes(
			#load("./assets/textures/meteor_detailedLarge.png"),
		),
		meteor_detailedSmall       = k1.load_texture_from_bytes(
			#load("./assets/textures/meteor_detailedSmall.png"),
		),
		meteor_large               = k1.load_texture_from_bytes(
			#load("./assets/textures/meteor_large.png"),
		),
		meteor_small               = k1.load_texture_from_bytes(
			#load("./assets/textures/meteor_small.png"),
		),
		meteor_squareDetailedLarge = k1.load_texture_from_bytes(
			#load("./assets/textures/meteor_squareDetailedLarge.png"),
		),
		meteor_squareDetailedSmall = k1.load_texture_from_bytes(
			#load("./assets/textures/meteor_squareDetailedSmall.png"),
		),
		meteor_squareLarge         = k1.load_texture_from_bytes(
			#load("./assets/textures/meteor_squareLarge.png"),
		),
		meteor_squareSmall         = k1.load_texture_from_bytes(
			#load("./assets/textures/meteor_squareSmall.png"),
		),
		satellite_A                = k1.load_texture_from_bytes(
			#load("./assets/textures/satellite_A.png"),
		),
		satellite_B                = k1.load_texture_from_bytes(
			#load("./assets/textures/satellite_B.png"),
		),
		satellite_C                = k1.load_texture_from_bytes(
			#load("./assets/textures/satellite_C.png"),
		),
		satellite_D                = k1.load_texture_from_bytes(
			#load("./assets/textures/satellite_D.png"),
		),
		ship_A                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_A.png"),
		),
		ship_B                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_B.png"),
		),
		ship_C                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_C.png"),
		),
		ship_D                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_D.png"),
		),
		ship_E                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_E.png"),
		),
		ship_F                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_F.png"),
		),
		ship_G                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_G.png"),
		),
		ship_H                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_H.png"),
		),
		ship_I                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_I.png"),
		),
		ship_J                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_J.png"),
		),
		ship_K                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_K.png"),
		),
		ship_L                     = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_L.png"),
		),
		ship_sidesA                = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_sidesA.png"),
		),
		ship_sidesB                = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_sidesB.png"),
		),
		ship_sidesC                = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_sidesC.png"),
		),
		ship_sidesD                = k1.load_texture_from_bytes(
			#load("./assets/textures/ship_sidesD.png"),
		),
		star_large                 = k1.load_texture_from_bytes(
			#load("./assets/textures/star_large.png"),
		),
		star_medium                = k1.load_texture_from_bytes(
			#load("./assets/textures/star_medium.png"),
		),
		star_small                 = k1.load_texture_from_bytes(
			#load("./assets/textures/star_small.png"),
		),
		star_tiny                  = k1.load_texture_from_bytes(
			#load("./assets/textures/star_tiny.png"),
		),
		station_A                  = k1.load_texture_from_bytes(
			#load("./assets/textures/station_A.png"),
		),
		station_B                  = k1.load_texture_from_bytes(
			#load("./assets/textures/station_B.png"),
		),
		station_C                  = k1.load_texture_from_bytes(
			#load("./assets/textures/station_C.png"),
		),
	}
}

Sounds :: struct {
	music_0:         k1.Audio_Stream,
	click_0:         k1.Audio_Buffer,
	laser_0:         k1.Audio_Buffer,
	explode_0:       k1.Audio_Buffer,
	laser_charge_up: k1.Audio_Buffer,
	win_0:           k1.Audio_Buffer,
	round_1:         k1.Audio_Buffer,
	round_2:         k1.Audio_Buffer,
	round_3:         k1.Audio_Buffer,
	hurt_sounds:     [dynamic]k1.Audio_Buffer,
	victory_0:       k1.Audio_Buffer,
	round_over_0:    k1.Audio_Buffer,
	attack_0:        k1.Audio_Buffer,
}

Textures :: struct {
	effect_purple:              k1.Texture,
	effect_yellow:              k1.Texture,
	enemy_A:                    k1.Texture,
	enemy_B:                    k1.Texture,
	enemy_C:                    k1.Texture,
	enemy_D:                    k1.Texture,
	enemy_E:                    k1.Texture,
	icon_crossLarge:            k1.Texture,
	icon_crossSmall:            k1.Texture,
	icon_exclamationLarge:      k1.Texture,
	icon_exclamationSmall:      k1.Texture,
	icon_plusLarge:             k1.Texture,
	icon_plusSmall:             k1.Texture,
	meteor_detailedLarge:       k1.Texture,
	meteor_detailedSmall:       k1.Texture,
	meteor_large:               k1.Texture,
	meteor_small:               k1.Texture,
	meteor_squareDetailedLarge: k1.Texture,
	meteor_squareDetailedSmall: k1.Texture,
	meteor_squareLarge:         k1.Texture,
	meteor_squareSmall:         k1.Texture,
	satellite_A:                k1.Texture,
	satellite_B:                k1.Texture,
	satellite_C:                k1.Texture,
	satellite_D:                k1.Texture,
	ship_A:                     k1.Texture,
	ship_B:                     k1.Texture,
	ship_C:                     k1.Texture,
	ship_D:                     k1.Texture,
	ship_E:                     k1.Texture,
	ship_F:                     k1.Texture,
	ship_G:                     k1.Texture,
	ship_H:                     k1.Texture,
	ship_I:                     k1.Texture,
	ship_J:                     k1.Texture,
	ship_K:                     k1.Texture,
	ship_L:                     k1.Texture,
	ship_sidesA:                k1.Texture,
	ship_sidesB:                k1.Texture,
	ship_sidesC:                k1.Texture,
	ship_sidesD:                k1.Texture,
	star_large:                 k1.Texture,
	star_medium:                k1.Texture,
	star_small:                 k1.Texture,
	star_tiny:                  k1.Texture,
	station_A:                  k1.Texture,
	station_B:                  k1.Texture,
	station_C:                  k1.Texture,
}


shutdown_sounds :: proc() {
	k1.destroy_audio_stream(sounds.music_0)
	k1.destroy_audio_buffer(sounds.click_0)
	k1.destroy_audio_buffer(sounds.laser_0)
	k1.destroy_audio_buffer(sounds.explode_0)
	k1.destroy_audio_buffer(sounds.laser_charge_up)
	k1.destroy_audio_buffer(sounds.win_0)
}

shutdown_textures :: proc() {
	k1.destroy_texture(textures.effect_purple)
	k1.destroy_texture(textures.effect_yellow)
	k1.destroy_texture(textures.enemy_A)
	k1.destroy_texture(textures.enemy_B)
	k1.destroy_texture(textures.enemy_C)
	k1.destroy_texture(textures.enemy_D)
	k1.destroy_texture(textures.enemy_E)
	k1.destroy_texture(textures.icon_crossLarge)
	k1.destroy_texture(textures.icon_crossSmall)
	k1.destroy_texture(textures.icon_exclamationLarge)
	k1.destroy_texture(textures.icon_exclamationSmall)
	k1.destroy_texture(textures.icon_plusLarge)
	k1.destroy_texture(textures.icon_plusSmall)
	k1.destroy_texture(textures.meteor_detailedLarge)
	k1.destroy_texture(textures.meteor_detailedSmall)
	k1.destroy_texture(textures.meteor_large)
	k1.destroy_texture(textures.meteor_small)
	k1.destroy_texture(textures.meteor_squareDetailedLarge)
	k1.destroy_texture(textures.meteor_squareDetailedSmall)
	k1.destroy_texture(textures.meteor_squareLarge)
	k1.destroy_texture(textures.meteor_squareSmall)
	k1.destroy_texture(textures.satellite_A)
	k1.destroy_texture(textures.satellite_B)
	k1.destroy_texture(textures.satellite_C)
	k1.destroy_texture(textures.satellite_D)
	k1.destroy_texture(textures.ship_A)
	k1.destroy_texture(textures.ship_B)
	k1.destroy_texture(textures.ship_C)
	k1.destroy_texture(textures.ship_D)
	k1.destroy_texture(textures.ship_E)
	k1.destroy_texture(textures.ship_F)
	k1.destroy_texture(textures.ship_G)
	k1.destroy_texture(textures.ship_H)
	k1.destroy_texture(textures.ship_I)
	k1.destroy_texture(textures.ship_J)
	k1.destroy_texture(textures.ship_K)
	k1.destroy_texture(textures.ship_L)
	k1.destroy_texture(textures.ship_sidesA)
	k1.destroy_texture(textures.ship_sidesB)
	k1.destroy_texture(textures.ship_sidesC)
	k1.destroy_texture(textures.ship_sidesD)
	k1.destroy_texture(textures.star_large)
	k1.destroy_texture(textures.star_medium)
	k1.destroy_texture(textures.star_small)
	k1.destroy_texture(textures.star_tiny)
	k1.destroy_texture(textures.station_A)
	k1.destroy_texture(textures.station_B)
	k1.destroy_texture(textures.station_C)
}

alpha_from_span :: proc(current_secs: f32, start_secs: f32, end_secs: f32) -> f32 {
	return math.clamp((current_secs - start_secs) / (end_secs - start_secs), 0.0, 1.0)
}

color_from_color_f32 :: proc(color: k1.Color_F32) -> k1.Color {
	return {
		u8(math.round(math.clamp(color.r, 0.0, 1.0) * 255)),
		u8(math.round(math.clamp(color.g, 0.0, 1.0) * 255)),
		u8(math.round(math.clamp(color.b, 0.0, 1.0) * 255)),
		u8(math.round(math.clamp(color.a, 0.0, 1.0) * 255)),
	}
}

distance_to_line_segment :: #force_inline proc(p, a, b: [2]f32) -> f32 {
	abx := b[0] - a[0]
	aby := b[1] - a[1]

	apx := p[0] - a[0]
	apy := p[1] - a[1]

	denom := abx * abx + aby * aby
	if denom == 0.0 {
		dx := apx
		dy := apy
		return math.sqrt(dx * dx + dy * dy)
	}

	t := (apx * abx + apy * aby) / denom

	if t < 0.0 {
		dx := apx
		dy := apy
		return math.sqrt(dx * dx + dy * dy)
	} else if t > 1.0 {
		dx := p[0] - b[0]
		dy := p[1] - b[1]
		return math.sqrt(dx * dx + dy * dy)
	}

	projx := a[0] + t * abx
	projy := a[1] + t * aby

	dx := p[0] - projx
	dy := p[1] - projy
	return math.sqrt(dx * dx + dy * dy)
}

