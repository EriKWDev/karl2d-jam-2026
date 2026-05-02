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
	k1.init(1280, 720, "Erik's Tower Defence", options = {window_mode = .Windowed_Resizable})
	// k1.init(1280, 720, "Erik's Tower Defence", options = {window_mode = .Borderless_Fullscreen})
	load_all_global_assets()

	k1.set_audio_stream_loop(sounds.music_0, true)
	k1.play_audio_stream(sounds.music_0)

}


placer_rotation: f32 = 0.0
placer_rotation_target: f32 = 0.0

start_time: time.Time
started := false

round := 0
played_for_round := false

start :: proc() {
	start_time = time.now()
	started = true
	played_for_round = false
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
}

Entity :: struct {
	position:          k1.Vec2,
	rotation:          f32,
	is_pointer_thing:  bool,
	is_laser:          bool,
	sprite:            k1.Texture,
	spawn_time:        time.Time,
	play_after_time:   time.Duration,
	played_0:          bool,
	initial_explosion: k1.Sound,
	played_1:          bool,
	laser:             k1.Sound,
	is_enemy:          bool,
}

level_0: []k1.Vec2 = {{0, 0}, {1, 0}, {1, 1}, {0, 1}}

level: Level

recent_explosions: [dynamic]time.Time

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

	extra := k1.Vec2{}
	for i in 1 ..= len(recent_explosions) {
		j := len(recent_explosions) - i
		r := recent_explosions[j]

		delta := time.diff(time.now(), r)

		d := f32(time.duration_seconds(delta))
		a := math.clamp(1.0 - math.pow(d / 0.5, 4.0), 0.0, 1.0)

		random_dir := k1.Vec2{rand.float32_range(-1.0, 1.0), rand.float32_range(-1.0, 1.0)}
		extra += a * 10.0 * random_dir * a

		if d > 2.0 {
			unordered_remove(&recent_explosions, j)
		}
	}

	camera := k1.Camera {
		zoom   = k1.get_window_scale(),
		offset = extra,
	}
	k1.set_camera(camera)

	k1.clear(k1.Color{41, 55, 64, 255})


	// We use the current time to spin and move the texture.
	t := k1.get_time()

	pos_x := f32(math.cos(t) * 200)
	pos_y := f32(math.sin(t) * 100)

	rot := f32(t * 1.5)

	scroll_speed := f32(0.1)
	scroll_delta := f32(0.0)

	d := k1.get_mouse_wheel_delta()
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

	if !started {
		if k1.mouse_button_went_down(.Left) | k1.mouse_button_went_down(.Right) {
			start()
		}
	} else {
		if k1.mouse_button_went_down(.Left) {
			click := k1.create_sound_from_audio_buffer(sounds.click_0)
			k1.set_sound_pitch(click, rand.float32_range(0.5, 1.8))
			k1.set_sound_volume(click, rand.float32_range(0.4, 0.6))
			k1.play_sound(click)

			laser_thing := Entity{}
			laser_thing.position = k1.get_mouse_position()
			laser_thing.spawn_time = time.now()
			// laser_thing.sprite = textures.ship_A
			laser_thing.sprite = textures.ship_H
			laser_thing.is_laser = true
			laser_thing.rotation = placer_rotation

			// k1.set_sound_volume(sounds.laser_charge_up, 1.0)
			charge := k1.create_sound_from_audio_buffer(sounds.laser_charge_up)
			k1.set_sound_pitch(charge, rand.float32_range(0.8, 1.2))

			k1.play_sound(charge)

			append(&level.lasers, laser_thing)

			pointer_thing := Entity{}
			pointer_thing.position = k1.get_mouse_position()
			pointer_thing.is_pointer_thing = true
			pointer_thing.spawn_time = time.now()
			append(&level.pointer_thingies, pointer_thing)
		}
	}

	if started {
		if !played_for_round {
			if round == 0 {
				dur := time.diff(start_time, time.now())
				if time.duration_seconds(dur) > 0.5 {
					r1 := k1.create_sound_from_audio_buffer(sounds.round_1)
					k1.play_sound(r1)
					played_for_round = true
				}
			}
		}
	}

	entity_containers: []^[dynamic]Entity = {
		&level.pointer_thingies,
		&level.lasers,
		&level.enemies,
	}

	for entities in entity_containers {
		m := len(entities)
		for i in 1 ..= m {
			j := m - i
			entity := &entities[j]
			life := time.diff(entity.spawn_time, time.now())
			lt := f32(time.duration_seconds(life))
			s := f32(1.0)

			if entity.is_pointer_thing {
				s = math.clamp(lt / 0.2, 0.0, 1.0)
				k1.draw_circle_outline(entity.position, s * 40.0, (1.0 - s) * 3.0, k1.WHITE, 32)
			}

			if entity.is_laser {
				if !entity.played_0 {
					if lt >= 1.0 {
						entity.played_0 = true
						explode := k1.create_sound_from_audio_buffer(sounds.explode_0)
						k1.set_sound_volume(explode, 0.8)
						k1.set_sound_pitch(explode, rand.float32_range(0.9, 1.3))
						entity.initial_explosion = explode
						k1.play_sound(explode)
					}
				}
				if !entity.played_1 {
					if lt >= 1.4 {
						append(&recent_explosions, time.now())

						entity.played_1 = true
						laser := k1.create_sound_from_audio_buffer(sounds.laser_0)
						k1.set_sound_pitch(laser, rand.float32_range(0.35, 0.5))
						k1.set_sound_loop(laser, true)
						k1.play_sound(laser)
						entity.laser = laser
					}
				}

				if entity.played_1 {
					it0 := math.clamp(math.pow(1.0 - (lt - 1.4), 3.0), 0.3, 1.0)
					it1 := math.clamp(1.0 - alpha_from_span(lt, 5.0, 7.8), 0.0, 1.0)
					fmt.println("", it0, it1)
					k1.set_sound_volume(entity.laser, math.min(it0, it1))
				}

				if lt >= 1.45 {
					t := math.clamp((lt - 1.45) / 1.455, 0.0, 1.0)
					w := 4.0 + math.sin(lt * 10.0) * 2.5

					// w = w * math.clamp((lt - 2.8) / 0.5, 1.0, 0.2)

					length := t * 6000.0

					a := entity.position
					b := a + rotation_to_direction(entity.rotation) * length

					k1.draw_line(a, b, w, k1.WHITE)
				}
				s = math.lerp(f32(0.3), 1.0, math.pow(math.clamp((lt - 0.3) / 1.2, 0.0, 1.0), 7.0))
				s = math.max(s, math.clamp(0.0, 0.5, lt / 2.2))
			}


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
			)

			if life > time.Second * 8 {
				k1.stop_sound(entity.initial_explosion)
				k1.stop_sound(entity.laser)
				unordered_remove(entities, j)
			}
		}

		if len(entities) > 0 {
			fmt.println("num entities: %", len(entities))
		}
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

	if started {
		k1.draw_line(pointer, pointer + 100.0 * placer_direction(), 2.0, k1.WHITE)
	}

	enemy_texture := textures.meteor_small
	tex_src := k1.get_texture_rect(enemy_texture)

	s := 1.0 + (0.5 * (1.0 + math.sin(5.0 * f32(k1.get_time()))))

	tex_dest := k1.Rect{pos_x + 600, 450 + pos_y, tex_src.w * s, tex_src.h * s}

	k1.draw_texture_fit(
		enemy_texture,
		tex_src,
		tex_dest,
		origin = {tex_dest.w / 2, tex_dest.h / 2},
		rotation = rot,
		tint = k1.RED,
	)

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
	}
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
	victory_0:       k1.Audio_Buffer,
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

