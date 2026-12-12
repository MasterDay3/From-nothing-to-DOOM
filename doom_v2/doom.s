; MINI-DOOM v6 для плати 65C02 PC (1 MHz, 32 KB Standalone ROM)
;
; Якість життя та близькість до справжнього Doom + реальні WAD-рівні E1M1-E1M3:
;   - 64x32 карта ($3400..$3BFF) з Freedoom1.wad (E1M1 Hangar, E1M2, E1M3);
;   - Керування як у Doom: одночасний рух+поворот, стрейф (MID+LEFT/RIGHT),
;     прискорення повороту (4 тап / 8 утримання), постріл/дія по відпусканню MID;
;   - Повноекранний 128x64 Automap у режимі слідування (MID+DOWN) із туманом війни SEEN;
;   - Анімовані двері з автозакриттям (4 с), таємні стіни (T_SECRET), перемикач EXIT;
;   - Дріб дробовика (aim assist по променях 30..34) + bullet puff при промаху;
;   - 3 типи ворогів (Pinky Demon, Zombieman, Imp із вогняною кулею) + HP + шум пострілу;
;   - HUD у стилі Doom (100% HP, броня R50%, патрони, 7-становий портрет + напрямок болю);
;   - Вибір складності (EASY/MEDIUM/HARD), Screen Melt, Intermission (KILLS/ITEMS/SECRET/TIME).

.include "lcd.inc"
.include "doom_defs.inc"

.ifndef PROF_EN
    PROF_EN = 0
.endif

T1CL = $6004
T1CH = $6005
T2CL = $6008
T2CH = $6009
ACR  = $600B
IER  = $600E

FB      = $0200         ; кадровий буфер 128x64 (1 KB)
SEEN    = SEEN_BASE     ; 256B: бітова маска бачених клітинок 64x32 для Automap!
GSTATE  = $0700         ; 256B: розширений стан Doom (типи/HP ворогів, двері, фаєрбол, статистика)
MOBTYPE = GSTATE + $00  ; 16B: 0=Pinky, 1=Zombie, 2=Imp
MOBHP   = GSTATE + $10  ; 16B: HP ворога (1..3)
MOBALERT= GSTATE + $20  ; 16B: 0=спить, 1=прокинувся (зір або постріл!)
MELT_Y  = GSTATE + $30  ; 16B: поточний зсув колонок screen melt

fb_active      = GSTATE + $40
fb_x_hi        = GSTATE + $41
fb_x_lo        = GSTATE + $42
fb_y_hi        = GSTATE + $43
fb_y_lo        = GSTATE + $44
fb_dx          = GSTATE + $45
fb_dy          = GSTATE + $46
fb_tick        = GSTATE + $47

door_anim_x    = GSTATE + $48
door_anim_y    = GSTATE + $49
door_anim_step = GSTATE + $4A
fb_redraw_pending = GSTATE + $4B ; foreground flight update awaiting a 3D frame
; $4C..$4D: вільно

items_taken    = GSTATE + $4E
level_items    = GSTATE + $4F
secrets_found  = GSTATE + $50
level_secrets  = GSTATE + $51
level_sec      = GSTATE + $52
level_min      = GSTATE + $53
sec_sub        = GSTATE + $54
skill          = GSTATE + $55
armor          = GSTATE + $56
prev_armor     = GSTATE + $57
face_dir       = GSTATE + $58
grin_timer     = GSTATE + $59
exit_flipped   = GSTATE + $5A
puff_on        = GSTATE + $5B
turn_hold      = GSTATE + $5C
mid_chord      = GSTATE + $5D
map_mode       = GSTATE + $5E
map_prev_x     = GSTATE + $5F
map_prev_y     = GSTATE + $60
move_ang       = GSTATE + $61
move_did       = GSTATE + $62
turn_did       = GSTATE + $63
; $64: вільно
int_pct_div    = GSTATE + $65

irq_cur        = GSTATE + $66
irq_rise       = GSTATE + $67

; Холодні змінні, перенесені з ZP у вільний хвіст GSTATE ($0768..$079C)
total_kills    = GSTATE + $68
level          = GSTATE + $69
level_mobs     = GSTATE + $6A
pick_count     = GSTATE + $6B
won            = GSTATE + $6C
hurt_face      = GSTATE + $6D
msg_id         = GSTATE + $6E
msg_timer      = GSTATE + $6F
hit_id         = GSTATE + $70
hit_x          = GSTATE + $71
hit_y          = GSTATE + $72
hit_dist       = GSTATE + $73
hit_mob_idx    = GSTATE + $74
last_act_tick  = GSTATE + $75
rep_delay      = GSTATE + $76
btn_fifo       = GSTATE + $77   ; 8B ($0777..$077E)
btn            = GSTATE + $7F
btn_prev       = GSTATE + $80
mob_active     = GSTATE + $81
mob_pending    = GSTATE + $82
mob_timer      = GSTATE + $83
mob_vis_moved  = GSTATE + $84
player_hit     = GSTATE + $85
mob_count      = GSTATE + $86
mob_idx        = GSTATE + $87
mob_x          = GSTATE + $88
mob_y          = GSTATE + $89
mob_dx         = GSTATE + $8A
mob_dy         = GSTATE + $8B
mob_sx         = GSTATE + $8C
mob_sy         = GSTATE + $8D
mob_los_x      = GSTATE + $8E
mob_los_y      = GSTATE + $8F
mob_err        = GSTATE + $90
mob_e2         = GSTATE + $91
mob_old_x      = GSTATE + $92
mob_old_y      = GSTATE + $93
mob_moved_x    = GSTATE + $94
prev_hp        = GSTATE + $95
prev_ammo      = GSTATE + $96
prev_kills     = GSTATE + $97
prev_lvl       = GSTATE + $98
prev_msg       = GSTATE + $99
hud_dirty      = GSTATE + $9A
force          = GSTATE + $9B
; $9C: вільно (prof_t0 при PROF_EN=1)
.if PROF_EN
prof_t0        = GSTATE + $9C
.endif
fb_ox          = GSTATE + $9D
fb_oy          = GSTATE + $9E
ADOOR_X        = GSTATE + $9F   ; 4B ($9F..$A2)
ADOOR_Y        = GSTATE + $A3   ; 4B ($A3..$A6)
ADOOR_T        = GSTATE + $A7   ; 4B ($A7..$AA)
rng_state      = GSTATE + $AB
door_anim_side = GSTATE + $AC
map_blink_prev = GSTATE + $AD
map_nose_x     = GSTATE + $AE
map_nose_y     = GSTATE + $AF
PREV_STOP      = GSTATE + $B0   ; 16B ($B0..$BF): попередній мінімальний top_y смуги bx
mob_glide_on   = GSTATE + $C0
mob_glide_tick = GSTATE + $C1
weapon_id      = GSTATE + $C2   ; 0 = Shotgun, 1 = Pistol
prev_weap      = GSTATE + $C3   ; для HUD draw_status
prev_draw_weap = GSTATE + $C4   ; для ROWDIRT покриття в draw_weapon
mob_atk_flash  = GSTATE + $C5   ; 1 = хоча б один ворог у спалаху атаки (MOBST == 3)
hit_confirm    = GSTATE + $C6   ; 1 = влучання по ворогу (маркер "X" на Кадрі 1)
prev_compass   = GSTATE + $C7   ; 0..3 = E/S/W/N для HUD draw_status
sg_blast_mode  = GSTATE + $C8   ; 1 = проекція ворогів виконує shotgun_apply_hit
SPR_COL_BUF    = GSTATE + $C9   ; 32B ($C9..$E8): розпакований стовпець спрайта 2-bpp
prev_spr_col   = GSTATE + $E9   ; індекс кешованого стовпця в SPR_COL_BUF ($FF=порожньо)

; Буфер знімка дверей для прозорого підняття ($1400..$14FF, 256B)
DOOR_TOP       = $1400
DOOR_BOT       = $1440
DOOR_CD        = $1480
DOOR_TCOL      = $14C0

MAP     = MAP_BASE      ; карта 64x32 у RAM (2 KB: 0=порожньо, 1..4=стіни, 5=секрет, 6=двері, 7=вихід!)
WALL_FB = $3C00         ; 896B ($3C00..$3F7F): кеш 3D стін без спрайтів/зброї

COLS    = $0A00         ; проєктовані стовпці стін (5 x 64B = 320B)
TOP     = COLS + $000
BOT     = COLS + $040
CD      = COLS + $080
TCOL    = COLS + $0C0
LIGHT   = COLS + $100

; Кільцевий кеш променів стін (8 x 64B = 512B, індексується через (cache_base + ri) & 63!)
CACHE   = $0B80
C_RDL   = CACHE + $000
C_RDH   = CACHE + $040
C_RIDX  = CACHE + $080  ; попередньо запакована 8-бітна сира відстань (1/16 клітинки)
C_TILE  = CACHE + $0C0
C_SIDE  = CACHE + $100
C_TCOL  = CACHE + $140
C_TX    = CACHE + $180
C_TY    = CACHE + $1C0

SHADOW  = $1000         ; копія екрана ST7920 (1 KB)

; Таблиці квадратів для ZP-множення ($1500..$1CFF)
SQLO    = $1500
SQHI    = $1700
NSQLO   = $1900
NSQHI   = $1B00

; Списки сутностей (демони + предмети окремо від MAP!) та видимі білборди ($1D00..$1EFF)
MOBX     = $1D00        ; 16B: X демона ($FF = мертвий)
MOBY     = $1D10        ; 16B: Y демона
MOBST    = $1D20        ; 16B: 0=живий, 1=біль/загибель, 2=труп на підлозі, 3=спалах атаки
PICKX    = $1D30        ; 16B: X предмета ($FF = підібраний)
PICKY    = $1D40        ; 16B: Y предмета
PICKT    = $1D50        ; 16B: 2 = аптечка, 3 = патрони

VIS_CD   = $1D60        ; 16B: перпендикулярна глибина білборда (1/16 клітинки)
VIS_SX   = $1D70        ; 16B: екранний центр sx + 64 (64..127 = екранні промені 0..63)
VIS_HW   = $1D80        ; 16B: напівширина у променях (1..31)
VIS_TYPE = $1D90        ; 16B: 0=демон, 1=загибель, 2=аптечка, 3=патрони
MOB_OX   = $1DA0        ; 16B: субклітинковий зсув X (0..6, 3 = центр!)
MOB_OY   = $1DB0        ; 16B: субклітинковий зсув Y (0..6, 3 = центр!)

; Таблиці точок входу в RAM-скалери (генеруються при старті у $0D80..$0F47, 456B!)
SCAL_ENT = $0D80
FLS_LO   = SCAL_ENT + 0 * 57
FLS_HI   = SCAL_ENT + 1 * 57
TSET_LO  = SCAL_ENT + 2 * 57
TSET_HI  = SCAL_ENT + 3 * 57
TORA_LO  = SCAL_ENT + 4 * 57
TORA_HI  = SCAL_ENT + 5 * 57
SPR_ELO  = SCAL_ENT + 6 * 57
SPR_EHI  = SCAL_ENT + 7 * 57

; Згенеровані при старті безмаскові RAM-скалери ($2000..$32C8)
FLS_STRIP  = $2000      ; 56 * 5 + 1 = 281B (швидкий вивід strip -> FB!)
TEX_SET    = $2380      ; 56 * 12 + 1 = 673 bytes
TEX_ORA    = $2780      ; 56 * 14 + 1 = 785 bytes
SPR_SCALER = $2C00      ; 56 * 31 + 1 = 1737B (unrolled billboard scaler: 20/34 тактів/px!)

ROWDIRT  = $3300        ; 64B: прапорці змінених рядків FB
.if PROF_EN
PROF_CAST_CYC   = $3340
PROF_RENDER_CYC = $3342
PROF_FLUSH_CYC  = $3344
PROF_CAST_TICKS = $3346
PROF_REN_TICKS  = $3347
PROF_FLS_TICKS  = $3348
PROF_ADAPT_CNT  = $3349
.endif

MAX_MOBS    = 16
MAX_PICKS   = 16
MAX_VIS     = 16
NUM_LEVELS  = 3
MAX_STEPS   = 30
DOOR_RANGE  = 32
WALL_MARGIN = $28

; Перевірка меж і вирівнювання всіх RAM-буферів (захист від тихого перекриття)
.assert (FB & $FF) = 0, error, "FB must be page-aligned"
.assert (SHADOW & $FF) = 0, error, "SHADOW must be page-aligned"
.assert (SQLO & $FF) = 0, error, "SQLO must be page-aligned"
.assert (SQHI & $FF) = 0, error, "SQHI must be page-aligned"
.assert (NSQLO & $FF) = 0, error, "NSQLO must be page-aligned"
.assert (NSQHI & $FF) = 0, error, "NSQHI must be page-aligned"
.assert (MAP & $3F) = 0, error, "MAP must be 64-byte aligned"
.assert (FB + $0400) <= SEEN, error, "FB overlaps SEEN"
.assert (SEEN + $0100) <= GSTATE, error, "SEEN overlaps GSTATE"
.assert (GSTATE + $EA) <= COLS, error, "GSTATE overlaps COLS"
.assert (COLS + $0140) <= CACHE, error, "COLS overlaps CACHE"
.assert (CACHE + $0200) <= SCAL_ENT, error, "CACHE overlaps SCAL_ENT"
.assert (SCAL_ENT + 8 * 57) <= SHADOW, error, "SCAL_ENT overlaps SHADOW"
.assert (SHADOW + $0400) <= DOOR_TOP, error, "SHADOW overlaps DOOR_TOP"
.assert (DOOR_TOP + $0100) <= SQLO, error, "DOOR_TOP overlaps SQLO"
.assert (NSQHI + $0200) <= MOBX, error, "NSQHI overlaps MOBX"
.assert (MOB_OY + MAX_MOBS) <= FLS_STRIP, error, "MOB_OY overlaps FLS_STRIP"
.assert (FLS_STRIP + VIEW_H * 5 + 1) <= TEX_SET, error, "FLS_STRIP overlaps TEX_SET"
.assert (TEX_SET + VIEW_H * 12 + 1) <= TEX_ORA, error, "TEX_SET overlaps TEX_ORA"
.assert (TEX_ORA + VIEW_H * 14 + 1) <= SPR_SCALER, error, "TEX_ORA overlaps SPR_SCALER"
.assert (SPR_SCALER + VIEW_H * 31 + 1) <= ROWDIRT, error, "SPR_SCALER overlaps ROWDIRT"
.if PROF_EN
.assert (ROWDIRT + 64) <= PROF_CAST_CYC, error, "ROWDIRT overlaps PROF"
.assert (PROF_ADAPT_CNT + 1) <= MAP, error, "PROF overlaps MAP"
.else
.assert (ROWDIRT + 64) <= MAP, error, "ROWDIRT overlaps MAP"
.endif
.assert (MAP + 2048) <= WALL_FB, error, "MAP overlaps WALL_FB"
.assert (WALL_FB + VIEW_H * 16) <= $4000, error, "WALL_FB exceeds 16KB RAM"
TICK         = 20000 - 2
TURN         = 8
TURN_FINE    = 4
MOB_VIS_DIST = 12
MAX_HP       = 100
MAX_ARMOR    = 100
MAX_AMMO     = 50

T_DEMON    = 10         ; hit_id для ворогів (не зберігається в MAP, не конфліктує з T_SECRET!)

BTN_MID   = %00001
BTN_UP    = %00010
BTN_DOWN  = %00100
BTN_LEFT  = %01000
BTN_RIGHT = %10000

ACT_WEAP     = (BTN_MID | BTN_UP) ; $03 — перемикання зброї (Shotgun <-> Pistol)
ACT_STRAFE_R = %00100000
ACT_STRAFE_L = %01000000
ACT_MAP      = %10000000

MSG_MEDKIT  = 1
MSG_AMMO    = 2
MSG_ARMOR   = 3
MSG_SECRET  = 4
MSG_SHOTGUN = 5
MSG_PISTOL  = 6

.zeropage
posX_lo:  .res 1
posX_hi:  .res 1
posY_lo:  .res 1
posY_hi:  .res 1
p_angle:  .res 1
hp:       .res 1
ammo:     .res 1
kills:    .res 1
muzzle:   .res 1
prev_muzzle: .res 1
half_res: .res 1
need_settle: .res 1
even_valid: .res 1      ; 1 = 32 парні промені вже пораховані в C_* та COLS (економія 43k при settle!)
even_cache_valid: .res 1 ; 1 = 32 парні промені валідні для cache_ang (4-променевий поворот!)
abort_en: .res 1
aborted:  .res 1
cache_valid: .res 1
cache_base:  .res 1     ; зсув кільцевого кешу (0..63), 0 копіювання на повороті!
cache_ang:   .res 1

ri:       .res 1
ri_end:   .res 1
ray_step: .res 1
ray_ang:  .res 1
cslot:    .res 1        ; індекс у кільцевому кеші C_* = (cache_base + ri) & 63
mapy:     .res 1
negx:     .res 1
ddxL:     .res 1
ddxH:     .res 1
ddyL:     .res 1
ddyH:     .res 1
sideXL:   .res 1
sideXH:   .res 1
sideYL:   .res 1
sideYH:   .res 1
rdL:      .res 1
rdH:      .res 1
side:     .res 1
diffL:    .res 1
diffH:    .res 1
idx:      .res 1
tile:     .res 1
m16L:     .res 1
m16H:     .res 1
p1:       .res 1
p2:       .res 1

zp_slo:   .res 2
zp_shi:   .res 2
zp_dlo:   .res 2
zp_dhi:   .res 2
x_slo:    .res 2
x_shi:    .res 2
x_dlo:    .res 2
x_dhi:    .res 2
y_slo:    .res 2
y_shi:    .res 2
y_dlo:    .res 2
y_dhi:    .res 2
posX_inv:     .res 1
posY_inv:     .res 1
start_map_lo: .res 1
start_map_hi: .res 1
cur_x_sgn:    .res 1
cur_y_sgn:    .res 1

tx:       .res 1
ty:       .res 1
map_ptr:  .res 2
dxl:      .res 1
dxh:      .res 1
dyl:      .res 1
dyh:      .res 1
candl:    .res 1
candh:    .res 1

tick:         .res 1
uptime_ticks: .res 1
irq_btn_prev: .res 1
fifo_wr:      .res 1
fifo_rd:      .res 1

yy:       .res 1
ptr:      .res 2
ptr2:     .res 2
ptr3:     .res 2
tex_ptr:  .res 2
spr_ptr:  .res 2
patch_ptr: .res 2
zp_jmp:   .res 3        ; JMP $0000 у ZP (9 тактів виклик замість 18!)
tmp:      .res 1
tmp2:     .res 1
cnt:      .res 1
nib:      .res 1
gy:       .res 1
gidx:     .res 1
col:      .res 1
bx:       .res 1
top_y:    .res 1
bot_y:    .res 1
min_bot:  .res 1
max_bot:  .res 1
frame_min_top: .res 1   ; тісні вертикальні межі для ROWDIRT [min_top..max_bot]
prev_min_top:  .res 1
frame_max_bot: .res 1
prev_max_bot:  .res 1
use_set:  .res 1        ; 1 = FLAT_SET (Ray 0), 0 = FLAT_ORA (Rays 1..3)
y_cur:    .res 1
strip_start: .res 1
vL:       .res 1
vH:       .res 1
vsL:      .res 1
vsH:      .res 1
cmask:    .res 1
cbright:  .res 1
fr:       .res 1
uu:       .res 1
vis_cnt:  .res 1        ; кількість видимих 2D-білбордів у поточному кадрі
bb_x0:    .res 1        ; поточний діапазон променів білборда [bb_x0 .. bb_x1]
bb_x1:    .res 1
bb_cd:    .res 1
bb_type:  .res 1
bb_dx4:   .res 1        ; знакові координати сутності відносно гравця (4.4)
bb_dy4:   .res 1
bb_czL:   .res 1
bb_czH:   .res 1
bb_cxL:   .res 1
bb_cxH:   .res 1
lcd_byte:     .res 1
lcd_b0:       .res 1
lcd_rofs:     .res 1
lcd_nxt:      .res 1
prev_seen_x:  .res 1
prev_seen_y:  .res 1
cam_cos_abs:  .res 1
cam_cos_sgn:  .res 1
cam_sin_abs:  .res 1
cam_sin_sgn:  .res 1
usL:          .res 1
usH:          .res 1
bb_vis_drawn: .res 1
bb_step2:     .res 1
strip_min_top:.res 1
wall_fb_valid:  .res 1
wall_min_top:   .res 1
wall_max_bot:   .res 1
bob_prev_phase: .res 1
DOOR_DETAIL_DEPTH = 48 ; Three cells. Beyond this, the shutter reads better as slats.
WALL_TONE_BYTES = 12
z_litBD:  .res WALL_TONE_BYTES ; Four row phases each for face, recess and bevel.
WALL_RECESS = 12
WALL_BEVEL  = 5
TEX_SCHEDULE_BYTES = (VIEW_H + 7) / 8
tex_schedule: .res TEX_SCHEDULE_BYTES
strip:    .res VIEW_H   ; 56 байтів вертикальної смуги

.segment "CODE"
reset:
    ldx #$FF
    txs
    sei
    lda #$4C
    sta zp_jmp
    jsr via_init
    jsr init_mul_tables
    jsr init_ram_scalers
    lda #$FF
    sta prev_spr_col
    jsr lcd_init
    lda #%01000000
    sta ACR
    lda #<TICK
    sta T1CL
    lda #>TICK
    sta T1CH
    lda #%11000000
    sta IER
    stz tick
    stz uptime_ticks
    stz mob_active
    stz mob_pending
    stz irq_btn_prev
    stz fifo_wr
    stz fifo_rd
    stz mid_chord
    stz map_mode
    stz fb_active
    stz fb_redraw_pending
    lda #$A5
    sta rng_state
    lda #$FF
    sta door_anim_x
    ldx #3
@clr_ad0:
    sta ADOOR_X,x
    dex
    bpl @clr_ad0
    cli

    lda #$34
    jsr send_cmd_pipe
    lda #$36
    jsr send_cmd_pipe

    lda #1
    sta skill               ; за замовчуванням MEDIUM (Hurt Me Plenty)
    jsr wait_title_skill

new_campaign:
    stz level
    stz total_kills
    stz weapon_id
    lda #MAX_HP
    sta hp
    stz armor
    lda #16
    sta ammo

start_level:
    jsr load_level
    jsr show_level_intro
    jsr wait_mid
    jsr screen_melt

    lda #$80
    sta posX_lo
    sta posY_lo
    ldx level
    lda level_start_x,x
    sta posX_hi
    lda level_start_y,x
    sta posY_hi
    lda level_start_ang,x
    sta p_angle

    stz muzzle
    stz prev_muzzle
    stz half_res
    stz need_settle
    stz even_valid
    stz even_cache_valid
    stz abort_en
    stz aborted
    stz cache_valid
    stz cache_base
    stz kills
    stz won
    stz hurt_face
    stz face_dir
    stz grin_timer
    stz exit_flipped
    stz puff_on
    stz map_mode
    stz turn_hold
    stz fb_active
    stz fb_redraw_pending
    lda #$FF
    sta door_anim_x
    ldx #3
@clr_ad1:
    sta ADOOR_X,x
    dex
    bpl @clr_ad1
    stz door_anim_step
    stz level_sec
    stz level_min
    stz sec_sub
    stz msg_id
    stz msg_timer
    stz prev_min_top
    lda #VIEW_H
    sta prev_max_bot
    jsr reset_prev_stop
    stz wall_fb_valid
    stz bob_prev_phase
    stz mob_glide_on
    stz mob_glide_tick
    stz mob_atk_flash
    stz hit_confirm
    stz sg_blast_mode
    lda #$FF
    sta prev_weap
    sta prev_draw_weap
    sta prev_compass
    sta prev_spr_col
    lda #1
    sta hud_dirty
    sta force
    stz btn_prev
    jsr reveal_around_player

    sei
    stz fifo_wr
    stz fifo_rd
    stz mid_chord
    stz mob_pending
    ldx skill
    lda skill_mob_int,x
    sta mob_timer
    lda #1
    sta mob_active
    cli

    jsr update_view

; ==============================================================================
; Головний цикл:
;   - перевірка демонів і таймера повідомлень;
;   - кільцева черга btn_fifo (швидкі серії тапів не губляться);
;   - утримання кнопки за реальним часом uptime_ticks (0 мс мертвого сну!);
;   - прогресивне 32->64 уточнення з повторним використанням 32 парних променів!
; ==============================================================================
main_loop:
    jsr service_bg
    lda hp
    bne :+
    jmp died
:
@chk_fifo:
    jsr pop_fifo_btn
    beq @no_fifo_tap
    sta btn
    ldx btn_prev
    sta btn_prev
    stz turn_hold
    lda #7              ; перший автоповтор через 140 мс з нуля, або 40 мс при зміні кнопки!
    cpx #0
    beq :+
    lda #2
:   sta rep_delay
    jmp @act

@no_fifo_tap:
    lda irq_btn_prev
    bne @wait_for_hold
    stz btn_prev
    lda map_mode
    bne @idle_sleep
    lda need_settle
    beq @idle_sleep
    stz need_settle
    stz half_res
    lda #1
    sta abort_en
    stz aborted
    jsr update_view
    stz abort_en
    lda aborted
    beq main_loop
    lda #1
    sta need_settle
    sta half_res
    bra main_loop

@idle_sleep:
    lda fb_redraw_pending
    bne @fb_refresh
    jsr wait_tick
    bra main_loop

; No player frame consumed the flight update. Draw it before sleeping.
@fb_refresh:
    stz fb_redraw_pending
    lda map_mode
    bne :+
    stz abort_en
    jsr update_view_sprites_only
:   jmp main_loop

@wait_for_hold:
    ; Перевірка автоповтору за реальним часом uptime_ticks (0 мс сну!)
    lda irq_btn_prev
    cmp btn_prev
    bne @new_hold
    lda uptime_ticks
    sec
    sbc last_act_tick
    cmp rep_delay
    bcc @hold_sleep
    lda #2              ; наступні автоповтори кожні 40 мс (на 1 МГц -> 0 мс сну!)
    sta rep_delay
    lda #1
    sta turn_hold       ; утримання повороту прискорює крок 4 -> 8!
    bra @decode_hold

@new_hold:
    ldx btn_prev
    sta btn_prev
    cpx #0
    beq @nh_fresh
    ; Зберегти прискорення повороту, якщо напрямок повороту не змінився
    eor btn_prev
    pha
    txa
    eor btn_prev
    and #(BTN_LEFT | BTN_RIGHT)
    bne @nh_clr_th
    lda btn_prev
    and #(BTN_LEFT | BTN_RIGHT)
    bne @nh_keep_th
@nh_clr_th:
    stz turn_hold
@nh_keep_th:
    pla
    lda #2
    sta rep_delay
    bra @decode_hold
@nh_fresh:
    stz turn_hold
    lda #7
    sta rep_delay
@decode_hold:
    lda irq_btn_prev
    bit #BTN_MID
    beq @hold_arrows
    bit #BTN_LEFT
    beq :+
    lda #1
    sta mid_chord
    lda #ACT_STRAFE_L
    sta btn
    bra @act
:   bit #BTN_RIGHT
    beq @hold_sleep     ; не повторювати чистий MID або MID+DOWN!
    lda #1
    sta mid_chord
    lda #ACT_STRAFE_R
    sta btn
    bra @act
@hold_arrows:
    and #$1E
    beq @hold_sleep
    sta btn
    bra @act

@hold_sleep:
    lda fb_redraw_pending
    beq :+
    jmp @fb_refresh
:   jsr wait_tick
    jsr service_bg
    lda hp
    bne :+
    jmp died
:   jsr pop_fifo_btn
    beq @wait_check_rel
    sta btn
    stz turn_hold
    ldx btn_prev
    lda irq_btn_prev
    sta btn_prev
    lda #7
    cpx #0
    beq :+
    lda #2
:   sta rep_delay
    jmp @act
@wait_check_rel:
    lda irq_btn_prev
    beq :+
    jmp @wait_for_hold
:   jmp main_loop

@act:
    lda uptime_ticks
    sta last_act_tick
    jsr do_action
    lda hp
    bne :+
    jmp died
:   lda won
    beq :+
    jmp level_cleared
:   lda fb_redraw_pending
    beq :+
    jmp @fb_refresh
:   jmp main_loop

service_bg:
    jsr service_mobs
    lda hp
    beq @bg_dn
    jsr service_fireball
    lda hp
    beq @bg_dn
    jsr service_mob_glide
    jsr service_doors
    jsr check_msg_expire
    jsr check_grin_expire
    lda map_mode
    beq @chk_idle_bob
    lda uptime_ticks
    lsr
    lsr
    lsr
    lsr
    and #1
    cmp map_blink_prev
    beq @bg_dn
    sta map_blink_prev
    jsr automap_draw_mobs
    lda map_blink_prev
    bne :+
    jsr automap_draw_picks
:   jsr automap_draw_player
    lda posY_hi
    jsr automap_dirty_cell_y
    lda map_nose_y
    cmp #$FF
    beq :+
    jsr automap_dirty_cell_y
:   jmp lcd_flush
@chk_idle_bob:
    lda half_res
    bne @bg_dn
    lda wall_fb_valid
    beq @bg_dn
    lda irq_btn_prev
    bne @bg_dn
    lda vis_cnt
    beq @bg_dn
    lda uptime_ticks
    and #16
    cmp bob_prev_phase
    beq @bg_dn
    sta bob_prev_phase
    ldx vis_cnt
    dex
@ib_lp:
    lda VIS_TYPE,x
    bmi @do_idle_bob
    dex
    bpl @ib_lp
@bg_dn:
    rts
@do_idle_bob:
    stz abort_en
    jmp update_view_sprites_only

rng_next:
    lda rng_state
    lsr
    bcc :+
    eor #$B8
:   sta rng_state
    rts

check_msg_expire:
    lda msg_id
    beq @dn
    lda msg_timer
    bne @dn
    stz msg_id
    lda map_mode
    bne @dn
    lda #1
    sta hud_dirty
    jsr draw_status
    jmp lcd_flush_hud
@dn:
    rts

check_grin_expire:
    lda grin_timer
    bne @gd
    lda map_mode
    bne @gd
    lda face_dir
    cmp #6
    bne @gd
    stz face_dir
    lda #1
    sta hud_dirty
    jsr draw_status
    jmp lcd_flush_hud
@gd:
    rts

pop_fifo_btn:
    sei
    ldx fifo_rd
    cpx fifo_wr
    beq @empty
    ldy btn_fifo,x
    inx
    txa
    and #7
    sta fifo_rd
    cli
    tya
    rts
@empty:
    cli
    lda #0
    rts

died:
    stz mob_active
    jsr show_end_screen_died
    jsr wait_mid
    jsr screen_melt
    jmp new_campaign

level_cleared:
    stz mob_active
    jsr screen_melt
    jsr show_intermission
    jsr wait_mid
    inc level
    lda level
    cmp #NUM_LEVELS
    bcs @all_won
    jsr screen_melt
    ; Перехід на наступний рівень: зберегти HP/Armor (мінімум 50 HP), додати +8 патронів
    lda hp
    cmp #50
    bcs :+
    lda #50
    sta hp
:   lda ammo
    clc
    adc #8
    cmp #(MAX_AMMO + 1)
    bcc :+
    lda #MAX_AMMO
:   sta ammo
    jmp start_level

@all_won:
    jsr screen_melt
    jsr show_end_screen_victory
    jsr wait_mid
    jmp new_campaign

check_refine_abort:
    lda abort_en
    beq @no
    lda fifo_wr
    cmp fifo_rd
    bne @yes
    lda irq_btn_prev
    bne @yes
@no:
    clc
    rts
@yes:
    lda #1
    sta aborted
    sec
    rts

; --- Дії гравця: MID-shift, стрейф, одночасний рух+поворот, automap -----------
do_action:
    lda rng_state
    eor uptime_ticks
    bne :+
    lda #$A5
:   sta rng_state
    stz abort_en
    stz aborted
    lda btn
    bit #ACT_MAP
    beq @not_map_tgl
    lda map_mode
    eor #1
    sta map_mode
    beq @exit_map
    jmp enter_automap
@exit_map:
    jmp exit_automap

@not_map_tgl:
    lda map_mode
    beq @in_3d
    lda btn
    cmp #ACT_WEAP
    beq @map_no_mv
    bit #BTN_MID
    beq @map_move
    stz map_mode
    jmp exit_automap
@map_move:
    jsr apply_controls
    lda move_did
    ora turn_did
    beq @map_no_mv
    jmp automap_update_player
@map_no_mv:
    rts

@in_3d:
    lda btn
    cmp #ACT_WEAP
    bne @not_weap
    jmp toggle_weapon
@not_weap:
    bit #BTN_MID
    beq @not_mid
    jmp btn_action
@not_mid:
    jsr apply_controls
    lda move_did
    bne @do_move_32
    lda turn_did
    beq @none
    ; Чистий поворот: завжди чіткі 64 промені (без 32->64 ривка)!
    stz even_valid
    stz half_res
    stz need_settle
    jmp update_view
@do_move_32:
    stz even_valid
    lda #1
    sta half_res
    sta need_settle
    jmp update_view
@none:
    rts

toggle_weapon:
    lda weapon_id
    eor #1
    sta weapon_id
    clc
    adc #MSG_SHOTGUN
    sta msg_id
    lda #25
    sta msg_timer
    ; draw_status detects weapon messages and respects pending dirt.
    jmp update_view_sprites_only

; Виконати рух/поворот/стрейф із btn (повертає move_did, turn_did)
apply_controls:
    stz move_did
    stz turn_did
    lda btn
    bit #ACT_STRAFE_L
    beq @chk_sr
    lda p_angle
    sec
    sbc #64
    sta move_ang
    jmp move_along_angle
@chk_sr:
    bit #ACT_STRAFE_R
    beq @chk_arrows
    lda p_angle
    clc
    adc #64
    sta move_ang
    jmp move_along_angle
@chk_arrows:
    ; Поворот (крок 4 при тапі для точного прицілу, 8 при утриманні!)
    lda #TURN_FINE
    ldx turn_hold
    beq :+
    lda #TURN
:   sta tmp
    lda btn
    bit #BTN_LEFT
    beq @chk_rt
    lda p_angle
    sec
    sbc tmp
    sta p_angle
    lda #1
    sta turn_did
    bra @chk_fb
@chk_rt:
    bit #BTN_RIGHT
    beq @chk_fb
    lda p_angle
    clc
    adc tmp
    sta p_angle
    lda #1
    sta turn_did
@chk_fb:
    lda btn
    bit #BTN_UP
    beq @chk_dn
    lda p_angle
    sta move_ang
    jmp move_along_angle
@chk_dn:
    bit #BTN_DOWN
    beq @ctrl_dn
    lda p_angle
    eor #$80
    sta move_ang
    jmp move_along_angle
@ctrl_dn:
    rts

; --- MIDDLE (по відпусканню без стрейфу/карти): постріл або взаємодія ------
btn_action:
    jsr recast_center
    lda hit_id
    cmp #T_DEMON
    beq @shoot
    lda hit_dist
    cmp #DOOR_RANGE
    bcs @shoot
    lda hit_id
    cmp #T_DOOR
    bne :+
    jmp @door
:   cmp #T_SECRET
    bne :+
    jmp @secret
:   cmp #T_EXIT
    bne @shoot
    jmp @exit

@shoot:
    lda weapon_id
    bne @fire_pistol    ; Пістолет: нескінченні набої, точний швидкий постріл!
    lda ammo
    bne @fire_sg
    ; An empty shotgun draws the sidearm and fires on the same input.
    lda #1
    sta weapon_id
    lda #MSG_PISTOL
    sta msg_id
    lda #25
    sta msg_timer
    bra @fire_pistol
@fire_sg:
    dec ammo
    stz hit_confirm
    lda #1
    sta sg_blast_mode
    jsr project_billboards_only
    stz sg_blast_mode
    stz half_res
    stz need_settle
    jsr wake_mobs_by_noise
    lda hit_confirm
    bne :+
    lda #1
    sta puff_on
:   lda #4
    bra @fire_do_f1

@fire_pistol:
    stz half_res
    stz need_settle
    stz hit_confirm
    jsr wake_mobs_by_noise
    lda hit_id
    cmp #T_DEMON
    bne @pistol_miss
    ldx hit_mob_idx
    lda #1
    sta MOBST,x         ; кадр болю / загибелі
    sta MOBALERT,x
    sta hit_confirm
    lda MOBHP,x
    beq :+
    dec a
:   sta MOBHP,x
    bra @pistol_f1
@pistol_miss:
    lda #1
    sta puff_on
@pistol_f1:
    lda #2              ; швидкий темп стрільби пістолета (40 мс)!
@fire_do_f1:
    pha
    lda #1
    sta muzzle
    jsr render_muzzle
    pla
    jsr pause_combat
    stz hit_confirm
    stz puff_on
    ; Фіналізувати всіх ворогів у стані болю (MOBST == 1)
    ldx #0
@fin_lp:
    cpx mob_count
    bcs @fin_done
    lda MOBST,x
    cmp #1
    bne @fin_nx
    lda MOBHP,x
    bne @fin_surv
    inc kills
    inc total_kills
    lda #2
    sta MOBST,x
    stz MOBALERT,x
    lda #3
    sta MOB_OX,x
    sta MOB_OY,x
    bra @fin_nx
@fin_surv:
    stz MOBST,x
@fin_nx:
    inx
    bra @fin_lp
@fin_done:
    lda weapon_id
    bne @shot_settle
    ; Shotgun Кадр 2: пересмикування затвора з вильотом гільзи (muzzle = 2)!
    lda #2
    sta muzzle
    jsr update_view_sprites_only
    lda #6
    jsr pause_combat

@shot_settle:
    ; Фінальний кадр: без повторного raycast'у стін — лише рендер стін + свіжі 2D білборди!
    stz muzzle
    jmp update_view_sprites_only

@door:
    stz half_res
    stz need_settle
    stz even_valid
    stz even_cache_valid
    stz cache_valid
    lda hit_x
    sta door_anim_x
    lda hit_y
    sta door_anim_y
    ; 1. Кастуємо з твердими дверима й робимо знімок колонок дверей у DOOR_* ($1400..$14FF)
    jsr cast_all
    ldx #63
@snap_lp:
    txa
    clc
    adc cache_base
    and #63
    tay
    lda C_TILE,y
    cmp #T_DOOR
    bne @snap_none
    lda C_TX,y
    cmp door_anim_x
    bne @snap_none
    lda C_TY,y
    cmp door_anim_y
    bne @snap_none
    lda C_SIDE,y
    sta door_anim_side
    lda TOP,x
    sta DOOR_TOP,x
    lda BOT,x
    sta DOOR_BOT,x
    lda CD,x
    sta DOOR_CD,x
    lda TCOL,x
    sta DOOR_TCOL,x
    bra @snap_nx
@snap_none:
    lda #$FF
    sta DOOR_CD,x
@snap_nx:
    dex
    bpl @snap_lp
    ; 2. Прибираємо двері з MAP, реєструємо в 4-слотовій таблиці ADOOR_*, кастуємо кімнату ПОЗАДУ!
    lda door_anim_x
    sta tx
    lda door_anim_y
    sta ty
    jsr get_tile
    lda #0
    sta (map_ptr)
    ldx #0
@find_ad:
    lda ADOOR_X,x
    cmp #$FF
    beq @got_ad
    inx
    cpx #4
    bcc @find_ad
    ldx #0
@got_ad:
    lda #$FF
    sta ADOOR_X,x       ; спочатку деактивуємо слот, щоб IRQ не закрив двері до запису таймера!
    lda door_anim_y
    sta ADOOR_Y,x
    lda #200            ; автозакриття через 4.0 секунди!
    sta ADOOR_T,x
    lda door_anim_x
    sta ADOOR_X,x
    stz cache_valid
    stz even_cache_valid
    stz even_valid
    jsr cast_all
    ; 3. 3 кадри підняття засувки поверх реальної кімнати позаду!
    lda #1
    sta door_anim_step
@danim:
    jsr update_view_sprites_only
    inc door_anim_step
    lda door_anim_step
    cmp #4
    bcc @danim
    stz door_anim_step
    lda #$FF
    sta door_anim_x
    jmp update_view_sprites_only

@secret:
    stz half_res
    stz need_settle
    stz even_valid
    stz even_cache_valid
    stz cache_valid
    lda hit_x
    sta tx
    lda hit_y
    sta ty
    jsr get_tile
    lda #0
    sta (map_ptr)
    inc secrets_found
    lda #MSG_SECRET
    sta msg_id
    lda #45
    sta msg_timer
    lda #6
    sta face_dir
    lda #50
    sta grin_timer
    jmp update_view

@exit:
    lda #1
    sta exit_flipped
    stz half_res
    stz need_settle
    jsr update_view
    lda #6
    jsr pause
    lda #1
    sta won
    rts

; Застосувати шкоду дробу та відкидання до ворога cnt (викликається з @aim_vis при sg_blast_mode=1)
shotgun_apply_hit:
    lda #1
    ldy bb_cd
    cpy #88
    bcs @ssh_dmg_ok
    lda #2
    cpy #48
    bcs @ssh_dmg_ok
    lda #3
@ssh_dmg_ok:
    sta p1
    ; Якщо ворог на краю конуса (|VIS_SX - 96| > VIS_HW + 2), -1 до шкоди (мін 1)
    lda tmp
    sec
    sbc #96
    bcs :+
    eor #$FF
    inc a
:   sta p2
    lda tmp2
    clc
    adc #2
    cmp p2
    bcs @ssh_apply
    lda p1
    cmp #2
    bcc @ssh_apply
    dec p1
@ssh_apply:
    ldx cnt
    lda #1
    sta MOBST,x
    sta MOBALERT,x
    sta hit_confirm
    lda MOBHP,x
    sec
    sbc p1
    bcs :+
    lda #0
:   sta MOBHP,x
    beq @sah_done
    lda bb_cd
    cmp #80
    bcc knockback_mob
@sah_done:
    rts

; Відкидання ворога X на 1 клітинку від гравця при близькому/середньому пострілі з дробовика (зберігає cnt!)
knockback_mob:
    lda #1
    sta mob_sx
    sta mob_sy
    lda MOBX,x
    sec
    sbc posX_hi
    bcs :+
    eor #$FF
    inc a
    ldy #$FF
    sty mob_sx
:   sta mob_dx
    lda MOBY,x
    sec
    sbc posY_hi
    bcs :+
    eor #$FF
    inc a
    ldy #$FF
    sty mob_sy
:   sta mob_dy
    lda MOBX,x
    sta tx
    lda MOBY,x
    sta ty
    lda mob_dx
    cmp mob_dy
    bcc @kb_y
    lda tx
    clc
    adc mob_sx
    cmp #64
    bcs @kb_done
    sta tx
    bra @kb_chk
@kb_y:
    lda ty
    clc
    adc mob_sy
    cmp #32
    bcs @kb_done
    sta ty
@kb_chk:
    lda tx
    cmp posX_hi
    bne :+
    lda ty
    cmp posY_hi
    beq @kb_done
:   phx
    jsr is_walkable
    plx
    bcc @kb_done
    lda MOBX,x
    sec
    sbc tx
    inc a
    tay
    lda kb_o,y
    sta MOB_OX,x
    lda MOBY,x
    sec
    sbc ty
    inc a
    tay
    lda kb_o,y
    sta MOB_OY,x
    lda tx
    sta MOBX,x
    lda ty
    sta MOBY,x
    lda #1
    sta mob_glide_on
    stz mob_glide_tick
@kb_done:
    rts

wake_mobs_by_noise:
    ldx #0
@wk_lp:
    cpx mob_count
    bcs @wk_dn
    lda MOBX,x
    cmp #$FF
    beq @wk_nx
    lda MOBST,x
    cmp #2
    beq @wk_nx
    lda MOBX,x
    sec
    sbc posX_hi
    bcs :+
    eor #$FF
    inc a
:   sta tmp
    lda MOBY,x
    sec
    sbc posY_hi
    bcs :+
    eor #$FF
    inc a
:   clc
    adc tmp
    ldy weapon_id
    bne @wk_pistol
    cmp #15             ; Дробовик гучний: будить до 14 клітинок!
    bra @wk_cmp
@wk_pistol:
    cmp #10             ; Пістолет тихіший: будить до 9 клітинок
@wk_cmp:
    bcs @wk_nx
    lda #1
    sta MOBALERT,x
@wk_nx:
    inx
    bra @wk_lp
@wk_dn:
    rts

; --- Точний перерахунок центральної цілі (стіна на промені 32 + 2D білборди) ---
recast_center:
    jsr prep_cast_invariants
    stz hit_id
    lda #$FF
    sta hit_dist
    sta hit_mob_idx
    lda #CENTER
    sta ri
    lda cache_base
    clc
    adc #CENTER
    and #63
    sta cslot
    lda p_angle
    sta ray_ang
    jsr cast_single_ray
    ldx cslot
    lda C_TILE,x
    beq @chk_mobs
    sta hit_id
    lda C_TX,x
    sta hit_x
    lda C_TY,x
    sta hit_y
    lda C_RIDX,x
    sta hit_dist
    sta CD+CENTER
@chk_mobs:
    ; Перевірити всі живі 2D-білборди демонів (чи перекриває демон центр 32 ближче за стіну)
    jmp project_billboards_only

; --- Рух із WALL_MARGIN, ковзанням, підбором предметів та відкриттям SEEN ----
ucos_step:
    lda ucos,y
    bpl @us_pos
    cmp #$80
    ror
    ldx #$FF
    rts
@us_pos:
    lsr
    adc #0
    ldx #0
    rts

move_along_angle:
    ldy move_ang
    jsr ucos_step
    sta dxl
    stx dxh
    lda move_ang
    sec
    sbc #64
    tay
    jsr ucos_step
    sta dyl
    stx dyh

@try_x:
    lda dxl
    ora dxh
    beq @try_y
    clc
    lda posX_lo
    adc dxl
    sta candl
    lda posX_hi
    adc dxh
    sta candh
    lda dxh
    bmi @mxn
    lda candl
    clc
    adc #WALL_MARGIN
    lda candh
    adc #0
    bra @cx
@mxn:
    lda candl
    sec
    sbc #WALL_MARGIN
    lda candh
    sbc #0
@cx:
    sta tx
    lda posY_lo
    sec
    sbc #WALL_MARGIN
    lda posY_hi
    sbc #0
    sta ty
    jsr is_walkable
    bcc @try_y
    ; Inside these margins both corners occupy the already checked cell.
    lda posY_lo
    cmp #WALL_MARGIN
    bcc @cx_second
    cmp #($100 - WALL_MARGIN)
    bcc @cx_commit
@cx_second:
    clc
    adc #WALL_MARGIN
    lda posY_hi
    adc #0
    sta ty
    jsr is_walkable
    bcc @try_y
@cx_commit:
    lda candl
    sta posX_lo
    lda candh
    sta posX_hi
    lda #1
    sta move_did

@try_y:
    lda dyl
    ora dyh
    beq @chk_moved
    clc
    lda posY_lo
    adc dyl
    sta candl
    lda posY_hi
    adc dyh
    sta candh
    lda dyh
    bmi @myn
    lda candl
    clc
    adc #WALL_MARGIN
    lda candh
    adc #0
    bra @cy
@myn:
    lda candl
    sec
    sbc #WALL_MARGIN
    lda candh
    sbc #0
@cy:
    sta ty
    lda posX_lo
    sec
    sbc #WALL_MARGIN
    lda posX_hi
    sbc #0
    sta tx
    jsr is_walkable
    bcc @chk_moved
    ; Inside these margins both corners occupy the already checked cell.
    lda posX_lo
    cmp #WALL_MARGIN
    bcc @cy_second
    cmp #($100 - WALL_MARGIN)
    bcc @cy_commit
@cy_second:
    clc
    adc #WALL_MARGIN
    lda posX_hi
    adc #0
    sta tx
    jsr is_walkable
    bcc @chk_moved
@cy_commit:
    lda candl
    sta posY_lo
    lda candh
    sta posY_hi
    lda #1
    sta move_did

@chk_moved:
    lda move_did
    bne :+
    rts                 ; заблоковано стіною: кеші й 64-ray вигляд залишаються цілими!
:   stz even_valid
    stz even_cache_valid
    stz cache_valid
    stz cache_base

@pickup_chk:
    ; Перевірка підбору предметів зі списку PICKX/PICKY
    ldx #0
@pk_lp:
    cpx pick_count
    bcs @done_mv
    lda PICKX,x
    cmp posX_hi
    bne @pk_nx
    lda PICKY,x
    cmp posY_hi
    bne @pk_nx
    lda PICKT,x
    cmp #2              ; 2 = аптечка (+25 HP), 3 = патрони (+8), 4 = броня (+50)
    beq @take_med
    cmp #4
    beq @take_arm
    ; Патрони
    lda ammo
    cmp #MAX_AMMO
    bcs @pk_nx
    clc
    adc #8
    cmp #(MAX_AMMO + 1)
    bcc :+
    lda #MAX_AMMO
:   sta ammo
    lda #MSG_AMMO
    bra @taken_common
@take_med:
    lda hp
    cmp #MAX_HP
    bcs @pk_nx
    clc
    adc #25
    cmp #(MAX_HP + 1)
    bcc :+
    lda #MAX_HP
:   sta hp
    lda #MSG_MEDKIT
    bra @taken_common
@take_arm:
    lda armor
    cmp #MAX_ARMOR
    bcs @pk_nx
    clc
    adc #50
    cmp #(MAX_ARMOR + 1)
    bcc :+
    lda #MAX_ARMOR
:   sta armor
    lda #MSG_ARMOR
@taken_common:
    sta msg_id
    lda #$FF
    sta PICKX,x
    inc items_taken
    lda #40
    sta msg_timer
    lda #6
    sta face_dir
    lda #40
    sta grin_timer
    bra @done_mv
@pk_nx:
    inx
    bra @pk_lp

@done_mv:
    jmp reveal_around_player

; Перевірка прохідності (стіни/двері/вихід у MAP + живі демони у MOBX/MOBY)
is_walkable:
    jsr get_tile
    bne @blk
    ldx #0
@ml:
    cpx mob_count
    bcs @ok
    lda MOBX,x
    cmp tx
    bne @mn
    lda MOBY,x
    cmp ty
    bne @mn
    lda MOBST,x
    cmp #2
    bne @blk
@mn:
    inx
    bra @ml
@ok:
    sec
    rts
@blk:
    clc
    rts

; --- Вороги: перемальовка 3D ТІЛЬКИ якщо рухався/атакував близький демон + pain border! --
service_mobs:
    sei
    lda mob_pending
    bne :+
    cli
    rts
:   dec mob_pending
    cli
    lda map_mode
    beq @sm_3d
    ; У режимі Automap: стерти старі позиції, оновити ворогів, перемалювати живих ворогів!
    lda map_blink_prev
    pha
    stz map_blink_prev
    jsr automap_draw_mobs
    jsr automap_draw_picks
    jsr update_enemies
    jsr clear_mob_atk_flash
    pla
    sta map_blink_prev
    beq :+
    jsr automap_draw_mobs
    jsr automap_draw_player
:   lda posY_hi
    jsr automap_dirty_cell_y
    lda map_nose_y
    cmp #$FF
    beq :+
    jsr automap_dirty_cell_y
:   jmp lcd_flush

@sm_3d:
    jsr update_enemies
    lda hp
    beq @done
    lda player_hit
    beq @no_hit
    stz abort_en
    lda #1
    sta hurt_face
    sta hud_dirty
    lda mob_vis_moved
    ora mob_atk_flash
    beq @hit_hud_only
    jsr update_view_sprites_only
    bra @hit_flash
@hit_hud_only:
    jsr draw_status
    jsr lcd_flush_hud
@hit_flash:
    jsr show_hurt_flash
    lda mob_atk_flash
    beq @done
    jsr clear_mob_atk_flash
    jmp update_view_sprites_only

@no_hit:
    lda mob_atk_flash
    beq @chk_vis_mv
    stz abort_en
    jsr update_view_sprites_only
    lda #4
    jsr pause
    jsr clear_mob_atk_flash
    jmp update_view_sprites_only
@chk_vis_mv:
    lda mob_vis_moved
    beq @done
    stz abort_en
    jmp update_view_sprites_only
@done:
    rts

clear_mob_atk_flash:
    ldx #0
@cma_lp:
    cpx mob_count
    bcs @cma_dn
    lda MOBST,x
    cmp #3
    bne :+
    stz MOBST,x
:   inx
    bra @cma_lp
@cma_dn:
    stz mob_atk_flash
    rts

show_hurt_flash:
    lda hp
    beq @shf_skip
    stz abort_en
    jsr invert_hud_fb
    jsr toggle_pain_border
    jsr lcd_flush
    lda #4
    jsr pause_combat
    jsr toggle_pain_border
    stz hurt_face
    lda #1
    sta hud_dirty
    jsr draw_status
    jmp lcd_flush
@shf_skip:
    rts

; Напрямлена 2px рамка болю по краях 3D-екрана (face_dir: 4=ліво, 5=право, 3=весь верх/боки)
toggle_pain_border:
    ldx #VIEW_H - 1
    lda #1
@tpb_dirt:
    sta ROWDIRT,x
    dex
    bpl @tpb_dirt

    lda #3              ; bit0=лівий край, bit1=правий край
    ldx face_dir
    cpx #4
    bne :+
    lda #1
    bra @tpb_go
:   cpx #5
    bne @tpb_go
    lda #2
@tpb_go:
    sta tmp             ; tmp = бітова маска країв (1=L, 2=R, 3=L+R)
    lsr
    bcc @tpb_no_l_top
    ldx #7
@tpb_tl:
    lda FB,x
    eor #$FF
    sta FB,x
    lda FB + 16,x
    eor #$FF
    sta FB + 16,x
    dex
    bpl @tpb_tl
@tpb_no_l_top:
    lda tmp
    and #2
    beq @tpb_no_r_top
    ldx #7
@tpb_tr:
    lda FB + 8,x
    eor #$FF
    sta FB + 8,x
    lda FB + 24,x
    eor #$FF
    sta FB + 24,x
    dex
    bpl @tpb_tr
@tpb_no_r_top:
    lda #<(FB + 32)
    sta ptr2
    lda #>(FB + 32)
    sta ptr2+1
    ldx #VIEW_H - 2
@tpb_lr:
    lda tmp
    lsr
    bcc :+
    lda (ptr2)
    eor #$C0
    sta (ptr2)
:   lda tmp
    and #2
    beq :+
    ldy #15
    lda (ptr2),y
    eor #$03
    sta (ptr2),y
:   jsr add_ptr2_16
    dex
    bne @tpb_lr
    rts

; Оскільки вороги — 2D білборди, їхній рух НЕ змінює карту стін (9 мс WALL_FB кеш!)
update_view_sprites_only:
.if PROF_EN
    jsr start_prof
.endif
    lda wall_fb_valid
    beq @uvs_render
    lda half_res
    bne @uvs_render
    lda muzzle
    cmp #1
    beq @uvs_render
    jsr restore_wall_fb
    lda wall_min_top
    sta frame_min_top
    lda wall_max_bot
    sta frame_max_bot
    bra @uvs_bb
@uvs_render:
    jsr render_view
    lda half_res
    bne @uvs_bb
    lda muzzle
    cmp #1
    beq @uvs_bb
    lda frame_min_top
    sta wall_min_top
    lda frame_max_bot
    sta wall_max_bot
    jsr save_wall_fb
    lda #1
    sta wall_fb_valid
@uvs_bb:
    lda cache_base
    clc
    adc #CENTER
    and #63
    tax
    lda C_TILE,x
    sta hit_id
    lda C_TX,x
    sta hit_x
    lda C_TY,x
    sta hit_y
    lda CD + CENTER
    sta hit_dist
    lda #$FF
    sta hit_mob_idx
    jsr render_billboards
    lda door_anim_step
    beq :+
    jsr reset_prev_stop
    jsr draw_rising_door
:
.if PROF_EN
    jsr stop_prof_render
.endif
    jsr draw_weapon
    jsr draw_status
.if PROF_EN
    jsr start_prof
    jsr present_3d_view
    jmp stop_prof_flush
.else
    jmp present_3d_view
.endif

; A complete 3D transfer presents the latest projectile state. Keep the
; request when progressive refinement aborts during an LCD flush.
present_3d_view:
    lda fb_redraw_pending
    beq @flush
    lda abort_en
    beq @presented
    jsr lcd_flush
    lda aborted
    bne @aborted
    stz fb_redraw_pending
@aborted:
    rts
@presented:
    stz fb_redraw_pending
@flush:
    jmp lcd_flush

save_wall_fb:
    ldx #0
@swf_p:
    lda FB + $100,x
    sta WALL_FB + $100,x
    lda FB + $101,x
    sta WALL_FB + $101,x
    lda FB + $200,x
    sta WALL_FB + $200,x
    lda FB + $201,x
    sta WALL_FB + $201,x
    inx
    inx
    bne @swf_p
    ldx #126
@swf_t:
    lda FB + $300,x
    sta WALL_FB + $300,x
    lda FB + $301,x
    sta WALL_FB + $301,x
    dex
    dex
    bpl @swf_t
    lda wall_min_top
    cmp #16
    bcs @swf_dn
    ldx #0
@swf_c:
    lda FB + $000,x
    sta WALL_FB + $000,x
    lda FB + $001,x
    sta WALL_FB + $001,x
    inx
    inx
    bne @swf_c
@swf_dn:
    rts

restore_wall_fb:
    ldx #0
@rwf_p:
    lda WALL_FB + $100,x
    sta FB + $100,x
    lda WALL_FB + $101,x
    sta FB + $101,x
    lda WALL_FB + $200,x
    sta FB + $200,x
    lda WALL_FB + $201,x
    sta FB + $201,x
    inx
    inx
    bne @rwf_p
    ldx #126
@rwf_t:
    lda WALL_FB + $300,x
    sta FB + $300,x
    lda WALL_FB + $301,x
    sta FB + $301,x
    dex
    dex
    bpl @rwf_t
    lda wall_min_top
    cmp #16
    bcs @rwf_chk_prev
    ldx #0
@rwf_c:
    lda WALL_FB + $000,x
    sta FB + $000,x
    lda WALL_FB + $001,x
    sta FB + $001,x
    inx
    inx
    bne @rwf_c
    rts
@rwf_chk_prev:
    lda prev_min_top
    cmp #16
    bcs @rwf_dn
    ldx #0
@rwf_z:
    stz FB + $000,x
    stz FB + $001,x
    inx
    inx
    bne @rwf_z
@rwf_dn:
    rts

invert_hud_fb:
    ldx #0
@inv:
    lda FB + VIEW_H * 16, x
    eor #$FF
    sta FB + VIEW_H * 16, x
    inx
    bpl @inv
    ldx #56
    lda #1
@mk:
    sta ROWDIRT,x
    inx
    cpx #64
    bne @mk
    rts

update_enemies:
    stz mob_vis_moved
    stz mob_atk_flash
    stz player_hit
    stz mob_idx
@loop:
    ldx mob_idx
    cpx mob_count
    bcs @done
    lda MOBX,x
    cmp #$FF
    beq @next
    lda MOBST,x
    cmp #2
    beq @next
    lda MOBX,x
    sta mob_x
    lda MOBY,x
    sta mob_y
    jsr mob_act
@next:
    inc mob_idx
    bra @loop
@done:
    rts

mob_act:
    lda #1
    sta mob_sx
    sta mob_sy
    lda posX_hi
    sec
    sbc mob_x
    bcs :+
    eor #$FF
    inc a
    ldx #$FF
    stx mob_sx
:   sta mob_dx
    lda posY_hi
    sec
    sbc mob_y
    bcs :+
    eor #$FF
    inc a
    ldx #$FF
    stx mob_sy
:   sta mob_dy
    clc
    adc mob_dx
    sta tmp             ; tmp = манхеттенська відстань до гравця
    cmp #15
    bcc :+
    rts
:   ldx mob_idx
    lda MOBALERT,x
    bne @awake
    ; Якщо ворог спить — прокидається лише при прямій видимості (відстань <= 10)
    lda tmp
    cmp #11
    bcs @done_sleep
    jsr mob_line_of_sight
    bcs @wake_up
@done_sleep:
    rts
@wake_up:
    ldx mob_idx
    lda #1
    sta MOBALERT,x
    rts                 ; 1 тік затримки реакції при пробудженні!

@awake:
    ldx mob_idx
    lda MOBTYPE,x
    bne :+
    jmp @act_pinky      ; 0 = Pinky Demon (ближній бій <= 2)
:   cmp #1
    bne :+
    jmp @act_zombie     ; 1 = Zombieman (стрілець <= 7)

    ; 2 = Imp: якщо далеко (>8) — рухається; якщо в LOS (<=8) і немає активної кулі — кидає фаєрбол!
:   lda tmp
    cmp #9
    bcc :+
    jmp @move
:   jsr mob_line_of_sight
    bcs :+
    jmp @move
:   lda tmp
    cmp #3
    bcc @imp_melee
    lda fb_active
    beq :+
    jmp @move
:
    ; Запустити вогняну кулю під точним кутом до гравця!
    lda mob_x
    sta fb_x_hi
    sta fb_ox
    lda #$80
    sta fb_x_lo
    lda mob_y
    sta fb_y_hi
    sta fb_oy
    lda #$80
    sta fb_y_lo
    ldy tmp
    lda fb_spd_lut,y
    sta tmp2
    ; fb_dx = sign(mob_sx) * (mob_dx * tmp2)
    lda #0
    ldx mob_dx
    beq @fb_st_dx
:   clc
    adc tmp2
    dex
    bne :-
    bit mob_sx
    bpl @fb_st_dx
    eor #$FF
    inc a
@fb_st_dx:
    sta fb_dx
    ; fb_dy = sign(mob_sy) * (mob_dy * tmp2)
    lda #0
    ldx mob_dy
    beq @fb_st_dy
:   clc
    adc tmp2
    dex
    bne :-
    bit mob_sy
    bpl @fb_st_dy
    eor #$FF
    inc a
@fb_st_dy:
    sta fb_dy
    stz fb_tick
    lda #1
    sta fb_active
    sta mob_atk_flash
    ldx mob_idx
    lda #3
    sta MOBST,x
    lda tmp
    cmp #(MOB_VIS_DIST + 1)
    bcs :+
    lda #1
    sta mob_vis_moved
:   rts
@imp_melee:
    lda #12
    bra @hit_melee

@act_zombie:
    lda tmp
    cmp #8
    bcs @move
    jsr mob_line_of_sight
    bcc @move
    lda tmp
    cmp #4
    bcc @zom_hit        ; впритул (<=3) влучає надійно
    jsr rng_next
    cmp #96             ; ~37.5% шанс промаху на середній/далекій дистанції!
    bcs @zom_hit
    rts
@zom_hit:
    jsr rng_next
    and #7
    clc
    adc #5              ; шкода 5..12 як у справжньому Doom!
    bra @hit_melee

@act_pinky:
    lda tmp
    cmp #3
    bcs @move
    jsr mob_line_of_sight
    bcc @move
    lda #16

@hit_melee:
    pha
    ldx mob_idx
    lda #3
    sta MOBST,x
    lda #1
    sta mob_atk_flash
    pla
    ldx mob_x
    ldy mob_y
    jmp damage_player

@move:
    ; Спочатку більша вісь (mob_dx >= mob_dy), далі менша, далі перпендикулярний обхід перешкоди!
    lda mob_dx
    cmp mob_dy
    bcc @y_first

    ; X -> Y -> перпендикулярний Y-обхід
    lda mob_x
    clc
    adc mob_sx
    sta tx
    lda mob_y
    sta ty
    jsr mob_try_move
    bcc :+
    rts
:   lda mob_dy
    beq @sidestep_y
    lda mob_x
    sta tx
    lda mob_y
    clc
    adc mob_sy
    sta ty
    jsr mob_try_move
    bcc @sidestep_y
    rts
@sidestep_y:
    lda mob_idx
    lsr
    lda #1
    bcc :+
    lda #$FF
:   sta cnt             ; перший перпендикулярний зсув (+1 або -1)
    lda mob_x
    sta tx
    lda mob_y
    clc
    adc cnt
    sta ty
    jsr mob_try_move
    bcs @done_mv2
    lda mob_y
    sec
    sbc cnt
    sta ty
    jmp mob_try_move

@y_first:
    lda mob_y
    clc
    adc mob_sy
    sta ty
    lda mob_x
    sta tx
    jsr mob_try_move
    bcs @done_mv2
    lda mob_dx
    beq @sidestep_x
    lda mob_x
    clc
    adc mob_sx
    sta tx
    lda mob_y
    sta ty
    jsr mob_try_move
    bcs @done_mv2
@sidestep_x:
    lda mob_idx
    lsr
    lda #1
    bcc :+
    lda #$FF
:   sta cnt
    lda mob_x
    clc
    adc cnt
    sta tx
    lda mob_y
    sta ty
    jsr mob_try_move
    bcs @done_mv2
    lda mob_x
    sec
    sbc cnt
    sta tx
    jmp mob_try_move
@done_mv2:
    rts

; Нанесення шкоди гравцю: A = базова шкода, X = src_x, Y = src_y
; Масштабує за skill (0: /2, 1: x1, 2: x1.5), ділить з бронею, виставляє напрямок болю face_dir!
damage_player:
    stx tx
    sty ty
    ldx skill
    beq @sk_easy
    cpx #2
    bne @sk_done
    sta tmp2
    lsr
    clc
    adc tmp2
    bra @sk_done
@sk_easy:
    lsr
    bne @sk_done
    lda #1
@sk_done:
    sta tmp2            ; tmp2 = scaled damage
    ; Броня поглинає половину шкоди, поки armor > 0
    lda armor
    beq @no_arm
    lda tmp2
    lsr
    beq @no_arm
    cmp armor
    bcc :+
    lda armor
:   sta tmp
    lda armor
    sec
    sbc tmp
    sta armor
    lda tmp2
    sec
    sbc tmp
    sta tmp2
@no_arm:
    lda hp
    sec
    sbc tmp2
    bcs :+
    lda #0
:   sta hp
    lda #1
    sta player_hit

    ; Визначити напрямок на джерело удару (cx > 0 -> праворуч face=5, cx < 0 -> ліворуч face=4)
    lda tx
    sec
    sbc posX_hi
    sta dxl
    lda ty
    sec
    sbc posY_hi
    sta dyl
    jsr calc_cam_trig
    ldy cam_cos_abs
    ldx cam_cos_sgn
    lda dyl
    jsr smul_cam        ; p2:p1 = dy * cos(a)
    lda p1
    sta bb_cxL
    lda p2
    sta bb_cxH
    ldy cam_sin_abs
    ldx cam_sin_sgn
    lda dxl
    jsr smul_cam
    lda bb_cxL
    sec
    sbc p1
    sta bb_cxL
    lda bb_cxH
    sbc p2
    bmi @hurt_l
    bne @hurt_r
    lda bb_cxL
    beq @hurt_c
@hurt_r:
    lda #5              ; біль праворуч
    sta face_dir
    rts
@hurt_l:
    lda #4              ; біль ліворуч
    sta face_dir
    rts
@hurt_c:
    lda #3
    sta face_dir
    rts

; --- Рух вогняної кулі Імпа (оновлення кожні 180 мс без блокування CPU!) ----
service_fireball:
    lda fb_active
    bne :+
    rts
:   lda fb_tick
    cmp #9              ; 9 тіків = 180 мс (~5.5 Гц, лишає запас CPU для стрейфу!)
    bcs :+
    rts
:   stz fb_tick

    ; Знаковий 8-бітний зсув по X на fb_dx
    lda fb_dx
    beq @fb_y
    bpl @fb_xp
    clc
    adc fb_x_lo
    sta fb_x_lo
    bcs @fb_y
    dec fb_x_hi
    bra @fb_y
@fb_xp:
    clc
    adc fb_x_lo
    sta fb_x_lo
    bcc @fb_y
    inc fb_x_hi

@fb_y:
    lda fb_dy
    beq @fb_chk
    bpl @fb_yp
    clc
    adc fb_y_lo
    sta fb_y_lo
    bcs @fb_chk
    dec fb_y_hi
    bra @fb_chk
@fb_yp:
    clc
    adc fb_y_lo
    sta fb_y_lo
    bcc @fb_chk
    inc fb_y_hi

@fb_chk:
    ; Підклітинковий хітбокс фаєрболу: |fb_x - posX| < $60 && |fb_y - posY| < $60 (0.375 клітинки)
    lda fb_x_lo
    sec
    sbc posX_lo
    sta tmp
    lda fb_x_hi
    sbc posX_hi
    beq @fb_dx_pos
    cmp #$FF
    bne @fb_wall
    lda tmp
    cmp #$A1            ; $100 - $5F = $A1 (для dx in [-$5F .. -1])
    bcc @fb_wall
    bra @fb_chk_y
@fb_dx_pos:
    lda tmp
    cmp #$60
    bcs @fb_wall
@fb_chk_y:
    lda fb_y_lo
    sec
    sbc posY_lo
    sta tmp
    lda fb_y_hi
    sbc posY_hi
    beq @fb_dy_pos
    cmp #$FF
    bne @fb_wall
    lda tmp
    cmp #$A1
    bcc @fb_wall
    bra @fb_hit_pl
@fb_dy_pos:
    lda tmp
    cmp #$60
    bcs @fb_wall
@fb_hit_pl:
    stz fb_active
    stz player_hit
    lda #12
    ldx fb_ox
    ldy fb_oy
    jsr damage_player
    lda hp
    beq @fb_done
    lda map_mode
    bne @fb_done
    lda #1
    sta hurt_face
    sta hud_dirty
    jsr update_view_sprites_only
    jmp show_hurt_flash

@fb_wall:
    lda fb_x_hi
    sta tx
    lda fb_y_hi
    sta ty
    jsr get_tile
    beq @fb_vis
    stz fb_active
@fb_vis:
    lda map_mode
    bne @fb_done
    lda irq_btn_prev
    bne @fb_defer
    lda fifo_rd
    cmp fifo_wr
    bne @fb_defer
    jmp update_view_sprites_only
@fb_defer:
    lda #1
    sta fb_redraw_pending
@fb_done:
    rts

; --- Автоматичне закриття до 4 дверей (із перевіркою WALL_MARGIN та Automap) -
service_doors:
    ldx #0
@sd_slot:
    lda ADOOR_X,x
    cmp #$FF
    beq @sd_next
    lda ADOOR_T,x
    bne @sd_next
    ; Перевірка межі WALL_MARGIN навколо гравця: [pos - WALL_MARGIN .. pos + WALL_MARGIN]
    lda posX_lo
    sec
    sbc #WALL_MARGIN
    lda posX_hi
    sbc #0
    cmp ADOOR_X,x
    beq :+
    bcs @sd_chk_mobs    ; min_x > door_x -> далеко
:   lda posX_lo
    clc
    adc #WALL_MARGIN
    lda posX_hi
    adc #0
    cmp ADOOR_X,x
    bcc @sd_chk_mobs    ; max_x < door_x -> далеко
    lda posY_lo
    sec
    sbc #WALL_MARGIN
    lda posY_hi
    sbc #0
    cmp ADOOR_Y,x
    beq :+
    bcs @sd_chk_mobs
:   lda posY_lo
    clc
    adc #WALL_MARGIN
    lda posY_hi
    adc #0
    cmp ADOOR_Y,x
    bcs @sd_delay
@sd_chk_mobs:
    ldy #0
@sd_ml:
    cpy mob_count
    bcs @sd_close
    lda MOBX,y
    cmp ADOOR_X,x
    bne @sd_mn
    lda MOBY,y
    cmp ADOOR_Y,x
    bne @sd_mn
    lda MOBST,y
    cmp #2
    bne @sd_delay
@sd_mn:
    iny
    bra @sd_ml
@sd_delay:
    lda #50             ; зачекати ще 1 секунду
    sta ADOOR_T,x
@sd_next:
    inx
    cpx #4
    bcc @sd_slot
    rts
@sd_close:
    phx
    lda ADOOR_X,x
    sta tx
    lda ADOOR_Y,x
    sta ty
    jsr get_tile
    lda #T_DOOR
    sta (map_ptr)
    plx
    lda #$FF
    sta ADOOR_X,x
    stz cache_valid
    stz even_cache_valid
    stz even_valid
    phx
    lda map_mode
    beq @sd_3d
    jsr automap_draw_cell
    lda ty
    jsr automap_dirty_cell_y
    jsr lcd_flush
    bra @sd_closed_dn
@sd_3d:
    ; Перемалювати, якщо двері поруч (|dx|+|dy| <= 12)
    lda tx
    sec
    sbc posX_hi
    bcs :+
    eor #$FF
    inc a
:   sta tmp
    lda ty
    sec
    sbc posY_hi
    bcs :+
    eor #$FF
    inc a
:   clc
    adc tmp
    cmp #13
    bcs @sd_closed_dn
    jsr update_view
@sd_closed_dn:
    plx
    bra @sd_next

mob_try_move:
    lda tx
    cmp posX_hi
    bne :+
    lda ty
    cmp posY_hi
    beq @blocked
:   ; Перевірка стін/дверей у MAP та інших демонів (предмети НЕ в MAP!)
    jsr is_walkable
    bcc @blocked
    ldx mob_idx
    lda tx
    sta MOBX,x
    lda ty
    sta MOBY,x
    lda #3
    ldy tx
    cpy mob_x
    beq @gx_set
    bcc @gx_neg
    lda #0              ; рух +X -> старт -0.75 клітинки (0->1->2->3)
    bra @gx_set
@gx_neg:
    lda #6              ; рух -X -> старт +0.75 клітинки (6->5->4->3)
@gx_set:
    sta MOB_OX,x
    lda #3
    ldy ty
    cpy mob_y
    beq @gy_set
    bcc @gy_neg
    lda #0
    bra @gy_set
@gy_neg:
    lda #6
@gy_set:
    sta MOB_OY,x
    lda #1
    sta mob_glide_on
    stz mob_glide_tick
    ; Позначити mob_vis_moved ТІЛЬКИ якщо демон у межах видимості (відстань <= MOB_VIS_DIST)
    lda tmp
    cmp #(MOB_VIS_DIST + 1)
    bcs @not_vis
    lda #1
    sta mob_vis_moved
@not_vis:
    sec
    rts
@blocked:
    clc
    rts

; --- Плавне ковзання ворогів (4 підкроки по 0.25 клітинки кожні 200 мс через WALL_FB!) -
service_mob_glide:
    lda mob_glide_on
    bne :+
    rts
:   lda mob_glide_tick
    cmp #10
    bcs :+
    rts
:   stz mob_glide_tick
    stz cnt
    stz mob_vis_moved
    ldx #0
@smg_lp:
    cpx mob_count
    bcs @smg_done
    lda MOBX,x
    cmp #$FF
    beq @smg_nx
    lda MOBST,x
    cmp #2
    beq @smg_nx
    stz tmp2
    lda MOB_OX,x
    cmp #3
    beq @smg_y
    bcc @smg_xinc
    dec a
    bra @smg_xst
@smg_xinc:
    inc a
@smg_xst:
    sta MOB_OX,x
    inc tmp2
    cmp #3
    beq @smg_y
    inc cnt
@smg_y:
    lda MOB_OY,x
    cmp #3
    beq @smg_vis
    bcc @smg_yinc
    dec a
    bra @smg_yst
@smg_yinc:
    inc a
@smg_yst:
    sta MOB_OY,x
    inc tmp2
    cmp #3
    beq @smg_vis
    inc cnt
@smg_vis:
    lda tmp2
    beq @smg_nx
    lda MOBX,x
    sec
    sbc posX_hi
    bcs :+
    eor #$FF
    inc a
:   sta tmp
    lda MOBY,x
    sec
    sbc posY_hi
    bcs :+
    eor #$FF
    inc a
:   clc
    adc tmp
    cmp #(MOB_VIS_DIST + 1)
    bcs @smg_nx
    lda #1
    sta mob_vis_moved
@smg_nx:
    inx
    bra @smg_lp
@smg_done:
    lda cnt
    bne :+
    stz mob_glide_on
:   lda mob_vis_moved
    beq @smg_ret
    lda map_mode
    bne @smg_ret
    lda irq_btn_prev
    bne @smg_ret
    stz abort_en
    jmp update_view_sprites_only
@smg_ret:
    rts

mob_line_of_sight:
    lda mob_x
    sta mob_los_x
    lda mob_y
    sta mob_los_y
    lda mob_dx
    sec
    sbc mob_dy
    sta mob_err
@step:
    lda mob_los_x
    sta mob_old_x
    lda mob_los_y
    sta mob_old_y
    lda mob_err
    asl
    sta mob_e2
    stz mob_moved_x
    clc
    adc mob_dy
    bmi @skip_x
    beq @skip_x
    lda mob_err
    sec
    sbc mob_dy
    sta mob_err
    lda mob_los_x
    clc
    adc mob_sx
    sta mob_los_x
    inc mob_moved_x
@skip_x:
    lda mob_e2
    sec
    sbc mob_dx
    bpl @check_target
    lda mob_err
    clc
    adc mob_dx
    sta mob_err
    lda mob_los_y
    clc
    adc mob_sy
    sta mob_los_y
    lda mob_moved_x
    beq @check_target
    lda mob_los_x
    sta tx
    lda mob_old_y
    sta ty
    jsr get_tile
    bne @blocked
    lda mob_old_x
    sta tx
    lda mob_los_y
    sta ty
    jsr get_tile
    bne @blocked
@check_target:
    lda mob_los_x
    cmp posX_hi
    bne @check_cell
    lda mob_los_y
    cmp posY_hi
    beq @visible
@check_cell:
    lda mob_los_x
    sta tx
    lda mob_los_y
    sta ty
    jsr get_tile
    bne @blocked
    jmp @step
@blocked:
    clc
    rts
@visible:
    sec
    rts

get_tile:
    phy
    lda ty
    and #31
    tay
    lda tx
    and #63
    ora map_row_lo,y
    sta map_ptr
    lda map_row_hi,y
    sta map_ptr+1
    ply
    lda (map_ptr)
    rts

; Позначити клітинку (tx, ty) у бітовій масці SEEN ($0600, 64x32 = 256B)
mark_seen_tx_ty:
    pha
    phx
    phy
    lda ty
    and #31
    tay
    lda tx
    and #63
    lsr
    lsr
    lsr
    ora seen_row_lo,y
    tax
    lda tx
    and #7
    tay
    lda SEEN,x
    ora bitmask8,y
    sta SEEN,x
    ply
    plx
    pla
    rts

reveal_around_player:
    ; SEEN has eight bytes per row. Advancing X by eight wraps row 31 to 0.
    lda posX_hi
    and #63
    lsr
    lsr
    lsr
    sta tmp
    ldy posY_hi
    dey
    tya
    and #31
    tax
    lda seen_row_lo,x
    ora tmp
    tax
    lda posX_hi
    and #7
    tay
    lda reveal_masks,y
    sta cnt
    cpy #0
    beq @left
    cpy #7
    beq @right
    ldy #3
@one_byte:
    lda SEEN,x
    ora cnt
    sta SEEN,x
    txa
    clc
    adc #8
    tax
    dey
    bne @one_byte
    rts

    ; At byte boundaries the third cell resides in a neighboring byte.
    ; Select a signed byte offset, wrapping within this row at x=0 or 63.
@left:
    ldy #$01
    txa
    and #7
    beq @wrap_left
    lda #$FF
    bra @neighbor
@wrap_left:
    lda #7
    bra @neighbor
@right:
    ldy #$80
    txa
    and #7
    cmp #7
    beq @wrap_right
    lda #1
    bra @neighbor
@wrap_right:
    lda #$F9
@neighbor:
    sta tmp
    sty tmp2
    ldy #3
@two_bytes:
    lda SEEN,x
    ora cnt
    sta SEEN,x
    phx
    txa
    clc
    adc tmp
    tax
    lda SEEN,x
    ora tmp2
    sta SEEN,x
    plx
    txa
    clc
    adc #8
    tax
    dey
    bne @two_bytes
    rts

; --- Розпакування 64x32 RLE-рівня + списки WAD-ворогів і предметів за skill --
load_level:
    lda #$FF
    sta prev_seen_x
    ; Очистити маску SEEN ($0600..$06FF)
    ldx #0
    lda #0
@clr_seen:
    sta SEEN,x
    inx
    bne @clr_seen

    ldx level
    lda level_ptr_lo,x
    sta ptr
    lda level_ptr_hi,x
    sta ptr+1
    lda #<MAP
    sta ptr2
    lda #>MAP
    sta ptr2+1
    jsr unpack_map_rle

    ; Завантажити ворогів зі списку lvl*_mobs (фільтр за skill: біти 0/1/2!)
    ldx #15
    lda #3
@clr_glide:
    sta MOB_OX,x
    sta MOB_OY,x
    dex
    bpl @clr_glide
    ldx level
    lda lvl_mobs_lo,x
    sta ptr
    lda lvl_mobs_hi,x
    sta ptr+1
    ldx skill
    lda skill_bit,x
    sta tmp             ; tmp = бітова маска складності (1, 2 або 4)
    stz mob_count
    ldy #0
@lm_lp:
    lda (ptr),y
    cmp #$FF
    beq @lm_done
    sta tx
    iny
    lda (ptr),y
    sta ty
    iny
    lda (ptr),y
    iny
    sta tmp2
    lsr
    lsr
    lsr
    lsr
    and tmp
    beq @lm_lp          ; цей ворог не спавниться на обраній складності!
    ldx mob_count
    cpx #MAX_MOBS
    bcs @lm_lp
    lda tx
    sta MOBX,x
    lda ty
    sta MOBY,x
    stz MOBST,x
    stz MOBALERT,x
    lda tmp2
    and #3
    sta MOBTYPE,x
    phy
    tay
    lda mob_init_hp,y   ; 0=Pinky(3), 1=Zombie(1), 2=Imp(2)
    sta MOBHP,x
    ply
    inc mob_count
    bra @lm_lp
@lm_done:
    lda mob_count
    sta level_mobs

    ; Завантажити предмети зі списку lvl*_picks
    ldx level
    lda lvl_picks_lo,x
    sta ptr
    lda lvl_picks_hi,x
    sta ptr+1
    stz pick_count
    ldy #0
@lp_lp:
    lda (ptr),y
    cmp #$FF
    beq @lp_done
    sta tx
    iny
    lda (ptr),y
    sta ty
    iny
    lda (ptr),y
    iny
    ldx pick_count
    cpx #MAX_PICKS
    bcs @lp_lp
    sta PICKT,x
    lda tx
    sta PICKX,x
    lda ty
    sta PICKY,x
    inc pick_count
    bra @lp_lp
@lp_done:
    lda pick_count
    sta level_items
    stz items_taken
    stz secrets_found
    ldx level
    lda level_secrets_cnt,x
    sta level_secrets
    rts

; 1-байтовий RLE карти (біти 7..3 = run-1 (0..31), біти 2..0 = tile 0..7) -> 2048 B у MAP
unpack_map_rle:
    ldy #0
@rle:
    lda (ptr),y
    pha
    lsr
    lsr
    lsr
    inc a
    tax                 ; X = довжина серії (1..32)
    pla
    and #7              ; A = tile (0..7)
    inc ptr
    bne :+
    inc ptr+1
:
@run:
    sta (ptr2),y
    inc ptr2
    bne :+
    inc ptr2+1
:   dex
    bne @run
    ldy ptr2+1
    cpy #>(MAP + 2048)
    ldy #0
    bcc @rle
    rts

; PackBits для логотипа: $80=EOF, bmi=(h^$FF)+1 повтор наступного байта, bpl=h+1 літералів
unpack_packbits_to_ptr2:
    ldy #0
@pb_next:
    lda (ptr),y
    cmp #$80
    beq @pb_done
    inc ptr
    bne :+
    inc ptr+1
:   cmp #$80
    bcs @pb_run
    inc a
    tax                 ; літерал: A+1 байт
@pb_lit:
    lda (ptr),y
    inc ptr
    bne :+
    inc ptr+1
:   sta (ptr2),y
    inc ptr2
    bne :+
    inc ptr2+1
:   dex
    bne @pb_lit
    bra @pb_next
@pb_run:
    eor #$FF
    inc a
    tax                 ; повтор: (h^$FF)+1 разів
    lda (ptr),y
    inc ptr
    bne :+
    inc ptr+1
:
@pb_rlp:
    sta (ptr2),y
    inc ptr2
    bne :+
    inc ptr2+1
:   dex
    bne @pb_rlp
    bra @pb_next
@pb_done:
    rts

; --- Таблиці квадратів (генеруються у RAM при старті, 0B ROM!) та RAM-скалери ---
init_mul_tables:
    stz p1
    stz p2
    ldx #0
@sq_lo_lp:
    lda p1
    sta SQLO,x
    sta NSQLO+255,x
    lda p2
    sta SQHI,x
    sta NSQHI+255,x
    txa
    eor #$FF
    tay
    lda p1
    sta NSQLO,y
    lda p2
    sta NSQHI,y
    inx
    beq @sq_256
    txa
    lsr
    bra @sq_add0
@sq_256:
    lda #$80
@sq_add0:
    clc
    adc p1
    sta p1
    bcc :+
    inc p2
:   cpx #0
    bne @sq_lo_lp

    lda p1
    sta NSQLO+511
    lda p2
    sta NSQHI+511

    ldx #0
@sq_hi_lp:
    lda p1
    sta SQLO+256,x
    lda p2
    sta SQHI+256,x
    inx
    txa
    lsr
    ora #$80
    clc
    adc p1
    sta p1
    bcc :+
    inc p2
:   cpx #0
    bne @sq_hi_lp

    lda #>SQLO
    sta zp_slo+1
    sta x_slo+1
    sta y_slo+1
    lda #>SQHI
    sta zp_shi+1
    sta x_shi+1
    sta y_shi+1
    lda #>NSQLO
    sta zp_dlo+1
    sta x_dlo+1
    sta y_dlo+1
    lda #>NSQHI
    sta zp_dhi+1
    sta x_dhi+1
    sta y_dhi+1
    rts

; Спільний генератор 4 смугових скалерів + запис 57 точок входу у (ptr3) / (ptr3+57)
build_strip_scaler:
    ldx #0
@bs_lp:
    txa
    tay
    lda ptr
    sta (ptr3),y
    clc
    tya
    adc #57
    tay
    lda ptr+1
    sta (ptr3),y
    ldy tmp
    dey
@bs_cp:
    lda (ptr2),y
    sta (ptr),y
    dey
    bpl @bs_cp
    txa
    and #3
    clc
    adc #<z_litBD
    sta candl           ; candl = <(z_litBD + (x & 3))
    txa
    clc
    adc #<strip
    sta candh           ; candh = <(strip + x)
    lda tmp2
    bne @bs_ora
    lda candl
    ldy #1
    sta (ptr),y
    lda candh
    ldy #3
    sta (ptr),y
    bra @bs_adv
@bs_ora:
    lda candh
    ldy #1
    sta (ptr),y
    ldy #5
    sta (ptr),y
    lda candl
    ldy #3
    sta (ptr),y
@bs_adv:
    ; Select the schedule byte for this group of eight rows.
    lda #5
    ldy tmp2
    beq :+
    lda #7
:   tay
    txa
    lsr
    lsr
    lsr
    clc
    adc #<tex_schedule
    sta (ptr),y
    clc
    lda ptr
    adc tmp
    sta ptr
    bcc :+
    inc ptr+1
:   inx
    cpx #VIEW_H
    bne @bs_lp
    ldy #VIEW_H
    lda ptr
    sta (ptr3),y
    ldy #(VIEW_H + 57)
    lda ptr+1
    sta (ptr3),y
    lda #$60            ; RTS
    ldy #0
    sta (ptr),y
    rts

init_ram_scalers:
    ; FLS_STRIP ($2000): 56 x 5B + 1 = 281B (lda strip+r / sta FB+r*16,y)
    lda #<FLS_STRIP
    sta ptr
    lda #>FLS_STRIP
    sta ptr+1
    stz tmp             ; FB + r*16 lo
    lda #>FB
    sta tmp2            ; FB + r*16 hi
    ldx #0
@gfls:
    lda ptr
    sta FLS_LO,x
    lda ptr+1
    sta FLS_HI,x
    ldy #4
@cfls:
    lda fls_row_tpl,y
    sta (ptr),y
    dey
    bpl @cfls
    txa
    clc
    adc #<strip
    ldy #1
    sta (ptr),y
    lda tmp
    ldy #3
    sta (ptr),y
    lda tmp2
    ldy #4
    sta (ptr),y
    clc
    lda tmp
    adc #16
    sta tmp
    bcc :+
    inc tmp2
:   clc
    lda ptr
    adc #5
    sta ptr
    bcc :+
    inc ptr+1
:   inx
    cpx #VIEW_H
    bne @gfls
    lda ptr
    sta FLS_LO+VIEW_H
    lda ptr+1
    sta FLS_HI+VIEW_H
    lda #$60
    ldy #0
    sta (ptr),y

    ; TEX_SET overwrites a strip lane using scheduled advances.
    lda #<TEX_SET
    sta ptr
    lda #>TEX_SET
    sta ptr+1
    lda #<tset_row_tpl
    sta ptr2
    lda #>tset_row_tpl
    sta ptr2+1
    lda #<TSET_LO
    sta ptr3
    lda #>TSET_LO
    sta ptr3+1
    lda #(tset_row_tpl_end - tset_row_tpl)
    sta tmp
    stz tmp2
    jsr build_strip_scaler

    ; TEX_ORA combines a strip lane using the same schedule.
    lda #<TEX_ORA
    sta ptr
    lda #>TEX_ORA
    sta ptr+1
    lda #<tora_row_tpl
    sta ptr2
    lda #>tora_row_tpl
    sta ptr2+1
    lda #<TORA_LO
    sta ptr3
    lda #>TORA_LO
    sta ptr3+1
    lda #(tora_row_tpl_end - tora_row_tpl)
    sta tmp
    lda #1
    sta tmp2
    jsr build_strip_scaler

    ; SPR_SCALER ($2C00): 56 x 31B + 1 = 1737B (20/34 тактів/px) + SPR_ELO/EHI
    lda #<SPR_SCALER
    sta ptr
    lda #>SPR_SCALER
    sta ptr+1
    stz tmp             ; FB + r*16 lo
    lda #>FB
    sta tmp2            ; FB + r*16 hi
    ldx #0
@gsp:
    lda ptr
    sta SPR_ELO,x
    lda ptr+1
    sta SPR_EHI,x
    ldy #30
@csp:
    lda spr_row_tpl,y
    sta (ptr),y
    dey
    bpl @csp
    lda tmp
    ldy #7
    sta (ptr),y
    ldy #14
    sta (ptr),y
    ldy #19
    sta (ptr),y
    lda tmp2
    ldy #8
    sta (ptr),y
    ldy #15
    sta (ptr),y
    ldy #20
    sta (ptr),y
    clc
    lda tmp
    adc #16
    sta tmp
    bcc :+
    inc tmp2
:   clc
    lda ptr
    adc #31
    sta ptr
    bcc :+
    inc ptr+1
:   inx
    cpx #VIEW_H
    bne @gsp
    lda ptr
    sta SPR_ELO+VIEW_H
    lda ptr+1
    sta SPR_EHI+VIEW_H
    lda #$60
    ldy #0
    sta (ptr),y
    rts

fls_row_tpl:
    lda strip           ; 0..1  (патч байт 1 = <(strip + r))
    sta FB,y            ; 2..4  (патч байти 3..4 = FB + r*16)
fls_row_tpl_end:
.assert (fls_row_tpl_end - fls_row_tpl) = 5, error, "fls_row_tpl must be 5 bytes"

tset_row_tpl:
    lda z_litBD,x
    sta strip
    asl tex_schedule
    bcc :+
    iny
    lda (tex_ptr),y
    tax
:
tset_row_tpl_end:
.assert (tset_row_tpl_end - tset_row_tpl) = 12, error, "TSET row size"
tora_row_tpl:
    lda strip
    ora z_litBD,x
    sta strip
    asl tex_schedule
    bcc :+
    iny
    lda (tex_ptr),y
    tax
:
tora_row_tpl_end:
.assert (tora_row_tpl_end - tora_row_tpl) = 14, error, "TORA row size"
spr_row_tpl:
    lda (spr_ptr),y     ; 0..1
    beq @sk             ; 2..3
    bmi @br             ; 4..5
    lda FB,x            ; 6..8  (патч 7..8)
    and cmask           ; 9..10
    bra @st             ; 11..12
@br:
    lda FB,x            ; 13..15 (патч 14..15)
    ora cbright         ; 16..17
@st:
    sta FB,x            ; 18..20 (патч 19..20)
@sk:
    lda vL              ; 21..22
    adc vsL             ; 23..24
    sta vL              ; 25..26
    tya                 ; 27
    adc vsH             ; 28..29 (Y + vsH + C < 96 < 256 -> завжди C = 0!)
    tay                 ; 30
spr_row_tpl_end:
.assert (spr_row_tpl_end - spr_row_tpl) = 31, error, "spr_row_tpl must be 31 bytes"

; Беззнакове 8x16 -> (p2:p1) = (A * m16H:m16L) >> 8
zp_mul8x16:
    cmp #0
    beq @m0
    cmp #$80
    beq @m80
    cmp #$40
    beq @m40
    sta zp_slo
    sta zp_shi
    eor #$FF
    sta zp_dlo
    sta zp_dhi
    ldy m16L
    beq @low0
    sec
    lda (zp_slo),y
    sbc (zp_dlo),y
    lda (zp_shi),y
    sbc (zp_dhi),y
    sta p1
    bra @do_hi
@m0:
    stz p1
    stz p2
    rts
@m80:
    lda m16H
    lsr
    sta p2
    lda m16L
    ror
    sta p1
    rts
@m40:
    lda m16H
    lsr
    sta p2
    lda m16L
    ror
    lsr p2
    ror
    sta p1
    rts
@low0:
    stz p1
@do_hi:
    ldy m16H
    beq @hi0
    cpy #1
    beq @hi1
    sec
    lda (zp_slo),y
    sbc (zp_dlo),y
    tax
    lda (zp_shi),y
    sbc (zp_dhi),y
    tay
    txa
    clc
    adc p1
    sta p1
    tya
    adc #0
    sta p2
    rts
@hi0:
    stz p2
    rts
@hi1:
    lda p1
    clc
    adc zp_slo
    sta p1
    lda #0
    adc #0
    sta p2
    rts

.if PROF_EN
; --- Заміри часу фаз через VIA T2 ---------------------------------------------
start_prof:
    lda uptime_ticks
    sta prof_t0
    lda #$FF
    sta T2CL
    sta T2CH
    rts

stop_prof_cast:
    ldx #0
    bra stop_prof_x
stop_prof_render:
    ldx #1
    bra stop_prof_x
stop_prof_flush:
    ldx #2
stop_prof_x:
    lda T2CL
    eor #$FF
    sta tmp
    lda T2CH
    eor #$FF
    pha
    txa
    asl
    tay
    lda tmp
    sta PROF_CAST_CYC,y
    pla
    sta PROF_CAST_CYC+1,y
    lda uptime_ticks
    sec
    sbc prof_t0
    sta PROF_CAST_TICKS,x
    rts
.endif

; --- Повний кадр --------------------------------------------------------------
update_view:
.if PROF_EN
    jsr start_prof
.endif
    jsr cast_all
    lda aborted
    bne @exit_early
.if PROF_EN
    jsr stop_prof_cast
    jsr start_prof
.endif
    jsr render_view
    lda aborted
    bne @exit_ab_ren
    lda half_res
    bne @uv_no_wfb
    lda muzzle
    cmp #1
    beq @uv_no_wfb
    lda exit_flipped
    bne @uv_no_wfb
    lda irq_btn_prev
    bne @uv_no_wfb
    lda frame_min_top
    sta wall_min_top
    lda frame_max_bot
    sta wall_max_bot
    jsr save_wall_fb
    lda #1
    sta wall_fb_valid
    bra @uv_bb
@uv_no_wfb:
    stz wall_fb_valid
@uv_bb:
    jsr render_billboards
.if PROF_EN
    jsr stop_prof_render
.endif
    jsr draw_weapon
    jsr draw_status
.if PROF_EN
    jsr start_prof
    jsr present_3d_view
    jmp stop_prof_flush
.else
    jmp present_3d_view
.endif
@exit_ab_ren:
    stz wall_fb_valid
    stz prev_min_top
    lda #VIEW_H
    sta prev_max_bot
    jsr reset_prev_stop
@exit_early:
    rts

reset_prev_stop:
    ldx #15
@rps:
    stz PREV_STOP,x
    dex
    bpl @rps
    rts

; ==============================================================================
; Raycaster DDA (тільки стіни — нуль спрайтів у DDA!):
;   - half_res = 1 + even_cache_valid: 32-ray КІЛЬЦЕВИЙ кеш повороту (ЛИШЕ 4 промені DDA!!);
;   - half_res = 1 після руху: 32 парні промені (без calc_wall_tcol -> flat Motion LOD!);
;   - half_res = 0 + cache_valid (на місці): 0 променів DDA!;
;   - half_res = 0 + even_valid: ПРОПУСКАЄ 32 парні промені (з урахуванням cache_base!),
;     ліниво дообчислює близькі TCOL, інтерполює/докастує лише непарні!
; ==============================================================================
try_turn_cache_delta:
    lda p_angle
    sec
    sbc cache_ang
    cmp #TURN_FINE
    beq @tt_r4
    cmp #TURN
    beq @tt_r8
    cmp #(256 - TURN_FINE)
    beq @tt_l4
    cmp #(256 - TURN)
    beq @tt_l8
    clc
    rts
@tt_r4:
    lda #TURN_FINE
    bra @tt_rn
@tt_r8:
    lda #TURN
@tt_rn:
    sta tmp
    lda cache_base
    clc
    adc tmp
    and #63
    sta cache_base
    lda #RAYS
    sec
    sbc tmp
    sta ri
    lda #RAYS
    sta ri_end
    lda p_angle
    clc
    adc #(RAYS / 2)
    sec
    sbc tmp
    sta ray_ang
    sec
    rts
@tt_l4:
    lda #TURN_FINE
    bra @tt_ln
@tt_l8:
    lda #TURN
@tt_ln:
    sta tmp
    lda cache_base
    sec
    sbc tmp
    and #63
    sta cache_base
    stz ri
    lda tmp
    sta ri_end
    lda p_angle
    sec
    sbc #(RAYS / 2)
    sta ray_ang
    sec
    rts

cast_all:
    jsr prep_cast_invariants
    stz wall_fb_valid
    stz hit_id
    lda #$FF
    sta hit_dist
    sta hit_mob_idx
.if PROF_EN
    stz PROF_ADAPT_CNT
.endif

    lda half_res
    bne @mode_32
    jmp @mode_64

@mode_32:
    stz cache_valid
    lda #2
    sta ray_step
    lda even_cache_valid
    beq @full_32
    jsr try_turn_cache_delta
    bcs @go_32

@full_32:
    stz cache_base
    stz ri
    lda #RAYS
    sta ri_end
    lda p_angle
    sec
    sbc #(RAYS / 2)
    sta ray_ang

@go_32:
    jsr cast_range
    lda aborted
    bne @ab1
    lda p_angle
    sta cache_ang
    lda #1
    sta even_cache_valid
    sta even_valid
    jmp project_32_rays
@ab1:
    stz cache_valid
    stz even_cache_valid
    stz even_valid
    rts

@mode_64:
    lda #1
    sta ray_step
    lda cache_valid
    bne :+
    jmp @adaptive_64
:   lda p_angle
    cmp cache_ang
    beq @same_64
    jsr try_turn_cache_delta
    bcc @adaptive_64

@t64_go:
    jsr cast_range
    lda aborted
    beq :+
    jmp @ab1
:   lda p_angle
    sta cache_ang
    lda #1
    sta cache_valid
    sta even_cache_valid
    stz even_valid
    jmp project_64_rays

@same_64:
    ; Позиція і кут не змінилися, cache_valid == 1 -> 0 променів DDA (лише оновити центр)!
    lda #CENTER
    sta ri
    clc
    adc cache_base
    and #63
    sta cslot
    jmp project_one_ray

; Адаптивний 64-променевий прохід (із повторним використанням 32 парних променів + cache_base!)
@adaptive_64:
    lda even_valid
    beq :+
    jmp @cast_r63       ; ВСІ 32 парні промені (та їхні TCOL) вже в C_* та COLS!
:
    ; Перехід з 32-ray ходьби на 64-ray поворот: зсунути кільцевий кеш і докинути 2 або 4 парних промені!
    lda even_cache_valid
    beq @full_even_64
    jsr try_turn_cache_delta
    bcc @full_even_64
    lda #2
    sta ray_step
    jsr cast_range
    lda aborted
    beq @cast_r63
    jmp @ab1

@full_even_64:
    stz cache_base
    lda #2
    sta ray_step
    stz ri
    lda #RAYS
    sta ri_end
    lda p_angle
    sec
    sbc #(RAYS / 2)
    sta ray_ang
    jsr cast_range
    lda aborted
    beq @cast_r63
    jmp @ab1

@cast_r63:
    ; Кинути крайній правий непарний промінь 63 (із кільцевим зсувом cache_base!)
    lda #63
    sta ri
    clc
    adc cache_base
    and #63
    sta cslot
    lda p_angle
    clc
    adc #31
    sta ray_ang
    jsr cast_single_ray

    ; Непарні промені 1, 3, ..., 61: кільцевий cslot = (cache_base + ri) & 63!
    lda #1
    sta ri
@odd_loop:
    jsr check_refine_abort
    bcs @ab_odd
    lda cache_base
    clc
    adc ri
    and #63
    sta cslot
    tax                 ; X = cslot (завжди непарний 1..63 -> X-1 завжди 0..62 без wrap!)
    inc a
    and #63
    tay                 ; Y = (cslot + 1) & 63 (коректно обробляє wrap 63 -> 0!)
    lda C_TILE-1,x
    beq @cast_odd
    cmp C_TILE,y
    bne @cast_odd
    lda C_SIDE-1,x
    cmp C_SIDE,y
    bne @cast_odd
    lda C_SIDE-1,x
    beq @chk_vert_face

    ; Горизонтальна грань (side=1): збігається Y клітинки, а |dX| <= 1
    lda C_TY-1,x
    cmp C_TY,y
    bne @cast_odd
    lda C_TX-1,x
    sec
    sbc C_TX,y
    beq @interp_ok
    cmp #1
    beq @interp_ok
    cmp #$FF
    bne @cast_odd
    bra @interp_ok

@chk_vert_face:
    ; Вертикальна грань (side=0): збігається X клітинки, а |dY| <= 1
    lda C_TX-1,x
    cmp C_TX,y
    bne @cast_odd
    lda C_TY-1,x
    sec
    sbc C_TY,y
    beq @interp_ok
    cmp #1
    beq @interp_ok
    cmp #$FF
    beq @interp_ok

@cast_odd:
    lda p_angle
    sec
    sbc #(RAYS / 2)
    clc
    adc ri
    sta ray_ang
    jsr cast_single_ray
    jmp @next_odd

@ab_odd:
    ; Парні слоти не зіпсовані — зберігаємо even_cache_valid та even_valid!
    stz cache_valid
    rts

@interp_ok:
.if PROF_EN
    inc PROF_ADAPT_CNT
.endif
    lda C_TILE-1,x
    sta C_TILE,x
    lda C_SIDE-1,x
    sta C_SIDE,x
    lda C_TX-1,x
    sta C_TX,x
    lda C_TY-1,x
    sta C_TY,x
    ; Середнє 16-бітної відстані та 8-бітного C_RIDX
    lda C_RDL-1,x
    clc
    adc C_RDL,y
    sta tmp
    lda C_RDH-1,x
    adc C_RDH,y
    lsr
    sta C_RDH,x
    lda tmp
    ror
    sta C_RDL,x
    lda C_RIDX-1,x
    clc
    adc C_RIDX,y
    ror
    sta C_RIDX,x
    ; Інтерполяція TCOL у межах тієї самої клітинки
    lda #$FF
    sta C_TCOL,x
    lda C_TX-1,x
    cmp C_TX,y
    bne @next_odd
    lda C_TY-1,x
    cmp C_TY,y
    bne @next_odd
    lda C_TCOL-1,x
    cmp #$FF
    beq @next_odd
    and #15
    sta tmp
    lda C_TCOL,y
    cmp #$FF
    beq @next_odd
    and #15
    clc
    adc tmp
    lsr
    sta tmp
    lda C_TCOL-1,x
    and #$F0
    ora tmp
    sta C_TCOL,x

@next_odd:
    lda ri
    clc
    adc #2
    sta ri
    cmp #63
    beq @finish_64
    jmp @odd_loop

@finish_64:
    lda #1
    sta cache_valid
    sta even_cache_valid
    lda p_angle
    sta cache_ang
    lda even_valid
    beq @proj_all_64
    stz even_valid
    ; Парні промені вже спроєктовані -> проєктуємо ТІЛЬКИ 32 непарні + оновити hit_id по центру!
    jsr project_odd_32_rays
    lda #CENTER
    sta ri
    clc
    adc cache_base
    and #63
    sta cslot
    jmp project_one_ray
@proj_all_64:
    jmp project_64_rays

; --- Діапазон променів DDA (із кільцевим індексом cslot) ----------------------
cast_range:
@loop:
    lda ri
    and #3
    bne :+
    jsr check_refine_abort
    bcs @done
:   lda cache_base
    clc
    adc ri
    and #63
    sta cslot
    jsr cast_single_ray
    lda ray_ang
    clc
    adc ray_step
    sta ray_ang
    lda ri
    clc
    adc ray_step
    sta ri
    cmp ri_end
    bne @loop
@done:
    rts

; --- Інваріанти кадру для cast_single_ray (LICM) ---
prep_cast_invariants:
    lda posX_lo
    eor #$FF
    sta posX_inv
    lda posY_lo
    eor #$FF
    sta posY_inv
    ldx posY_hi
    lda map_row_lo,x
    sta start_map_lo
    lda map_row_hi,x
    sta start_map_hi
    lda #$FF
    sta cur_x_sgn
    sta cur_y_sgn
    rts

; Обчислити (negx<<7)|(negy<<6) для кута A (зберігає Y, повертає X = A)
calc_ang_quad:
    tax
    ldy #0
    cmp #129
    bcc :+
    ldy #$40
:   sec
    sbc #65
    cmp #127
    tya
    bcs :+
    ora #$80
:   rts

; Згорнути кут A у [0..64] (зберігає Y, повертає X = згорнутий кут)
fold_ang64:
    and #$7F
    cmp #65
    bcc :+
    eor #$7F
    inc a
:   tax
    rts

; --- Один промінь DDA (cslot, ray_ang): 16-бітний диференціальний DDA! ---
cast_single_ray:
    lda ray_ang
    ldy #0
    cmp #129
    bcc :+
    ldy #$40
:   sec
    sbc #65
    cmp #127
    tya
    bcs :+
    ora #$80
:   sta negx            ; bit7 = negx, bit6 = negy
    lda ray_ang
    and #$7F
    cmp #65
    bcc :+
    eor #$7F
    inc a
:   sta tmp2
    tax
    lda dd_lo,x
    sta ddxL
    lda dd_hi,x
    sta ddxH

    lda negx
    and #$80
    cmp cur_x_sgn
    beq @xptr_ok
    sta cur_x_sgn
    cmp #0
    beq @x_pos
    lda posX_lo
    bra @x_set
@x_pos:
    lda posX_inv
@x_set:
    sta x_slo
    sta x_shi
    eor #$FF
    sta x_dlo
    sta x_dhi
@xptr_ok:
    ldy ddxL
    beq @x_low0
    sec
    lda (x_slo),y
    sbc (x_dlo),y
    lda (x_shi),y
    sbc (x_dhi),y
    bra @x_do_hi
@x_low0:
    lda #0
@x_do_hi:
    ldy ddxH
    cpy #1
    bne @x_hi_gen
    clc
    adc x_slo
    sta sideXL
    lda #0
    rol
    sta sideXH
    bra @y_setup
@x_hi_gen:
    cpy #0
    bne @x_hi_mul
    sta sideXL
    stz sideXH
    bra @y_setup
@x_hi_mul:
    sta sideXL
    sec
    lda (x_slo),y
    sbc (x_dlo),y
    tax
    lda (x_shi),y
    sbc (x_dhi),y
    tay
    txa
    clc
    adc sideXL
    sta sideXL
    tya
    adc #0
    sta sideXH

@y_setup:
    lda #64
    sec
    sbc tmp2
    tax
    lda dd_lo,x
    sta ddyL
    lda dd_hi,x
    sta ddyH

    lda negx
    and #$40
    cmp cur_y_sgn
    beq @yptr_ok
    sta cur_y_sgn
    cmp #0
    beq @y_pos
    lda posY_lo
    bra @y_set
@y_pos:
    lda posY_inv
@y_set:
    sta y_slo
    sta y_shi
    eor #$FF
    sta y_dlo
    sta y_dhi
@yptr_ok:
    ldy ddyL
    beq @y_low0
    sec
    lda (y_slo),y
    sbc (y_dlo),y
    lda (y_shi),y
    sbc (y_dhi),y
    bra @y_do_hi
@y_low0:
    lda #0
@y_do_hi:
    ldy ddyH
    cpy #1
    bne @y_hi_gen
    clc
    adc y_slo
    sta sideYL
    lda #0
    rol
    sta sideYH
    bra @dda_start
@y_hi_gen:
    cpy #0
    bne @y_hi_mul
    sta sideYL
    stz sideYH
    bra @dda_start
@y_hi_mul:
    sta sideYL
    sec
    lda (y_slo),y
    sbc (y_dlo),y
    tax
    lda (y_shi),y
    sbc (y_dhi),y
    tay
    txa
    clc
    adc sideYL
    sta sideYL
    tya
    adc #0
    sta sideYH

@dda_start:
    lda start_map_lo
    sta map_ptr
    lda start_map_hi
    sta map_ptr+1
    ldy posX_hi
    ldx #MAX_STEPS
    sec
    lda sideXL
    sbc sideYL
    sta diffL
    lda sideXH
    sbc sideYH
    sta diffH

    bit negx
    bmi @q_negx
    bvs @qpm_tr
    bra @qpp_entry
@qpm_tr:
    jmp @qpm_entry
@q_negx:
    bvs @qmm_tr
    jmp @qmp_entry
@qmm_tr:
    jmp @qmm_entry

    ; Квадрант ++ (iny, map_ptr += 64)
@qpp_entry:
    bcs @qpp_y
@qpp_x:
    iny
    lda (map_ptr),y
    bne @qpp_hx
    dex
    beq @miss_tr
    lda diffL
    adc ddxL
    sta diffL
    lda diffH
    adc ddxH
    sta diffH
    bmi @qpp_x
@qpp_y:
    lda map_ptr
    adc #63             ; +64 при C = 1
    sta map_ptr
    bcc :+
    inc map_ptr+1
:   lda (map_ptr),y
    bne @qpp_hy
    dex
    beq @miss_tr
    sec
    lda diffL
    sbc ddyL
    sta diffL
    lda diffH
    sbc ddyH
    sta diffH
    bpl @qpp_y
    bra @qpp_x
@qpp_hx:
    jmp @hit_x
@qpp_hy:
    jmp @hit_y
@miss_tr:
    jmp @miss_ray

    ; Квадрант -+ (dey, map_ptr += 64)
@qmp_entry:
    bcs @qmp_y
@qmp_x:
    dey
    lda (map_ptr),y
    bne @qmp_hx
    dex
    beq @miss_tr
    lda diffL
    adc ddxL
    sta diffL
    lda diffH
    adc ddxH
    sta diffH
    bmi @qmp_x
@qmp_y:
    lda map_ptr
    adc #63
    sta map_ptr
    bcc :+
    inc map_ptr+1
:   lda (map_ptr),y
    bne @qmp_hy
    dex
    beq @miss_tr
    sec
    lda diffL
    sbc ddyL
    sta diffL
    lda diffH
    sbc ddyH
    sta diffH
    bpl @qmp_y
    bra @qmp_x
@qmp_hx:
    jmp @hit_x
@qmp_hy:
    jmp @hit_y

    ; Квадрант +- (iny, map_ptr -= 64)
@qpm_entry:
    bcs @qpm_y
@qpm_x:
    iny
    lda (map_ptr),y
    bne @qpm_hx
    dex
    beq @miss_ray
    lda diffL
    adc ddxL
    sta diffL
    lda diffH
    adc ddxH
    sta diffH
    bmi @qpm_x
@qpm_y:
    lda map_ptr
    sbc #64
    sta map_ptr
    bcs :+
    dec map_ptr+1
    sec
:   lda (map_ptr),y
    bne @qpm_hy
    dex
    beq @miss_ray
    lda diffL
    sbc ddyL
    sta diffL
    lda diffH
    sbc ddyH
    sta diffH
    bpl @qpm_y
    bra @qpm_x
@qpm_hx:
    bra @hit_x
@qpm_hy:
    jmp @hit_y

    ; Квадрант -- (dey, map_ptr -= 64)
@qmm_entry:
    bcs @qmm_y
@qmm_x:
    dey
    lda (map_ptr),y
    bne @hit_x
    dex
    beq @miss_ray
    lda diffL
    adc ddxL
    sta diffL
    lda diffH
    adc ddxH
    sta diffH
    bmi @qmm_x
@qmm_y:
    lda map_ptr
    sbc #64
    sta map_ptr
    bcs :+
    dec map_ptr+1
    sec
:   lda (map_ptr),y
    bne @hit_y
    dex
    beq @miss_ray
    lda diffL
    sbc ddyL
    sta diffL
    lda diffH
    sbc ddyH
    sta diffH
    bpl @qmm_y
    bra @qmm_x

@miss_ray:
    ldx cslot
    stz C_TILE,x
    lda #$FF
    sta C_TCOL,x
    sta C_SIDE,x
    sta C_RIDX,x
    rts

@hit_x:
    sta tile
    sty tx
    lda map_ptr+1
    sec
    sbc #>MAP
    sta mapy
    lda map_ptr
    asl
    rol mapy
    asl
    rol mapy
    bit negx
    bmi @hx_neg
    tya
    sec
    sbc posX_hi
    bra @hx_n
@hx_neg:
    lda posX_hi
    sec
    sbc tx
@hx_n:
    dec a
    bne @hx_mul
    lda sideXL
    sta rdL
    lda sideXH
    sta rdH
    bra @hx_done
@hx_mul:
    ldy ddxL
    sty m16L
    ldy ddxH
    sty m16H
    ldy sideXL
    sty p1
    ldy sideXH
    sty p2
    jsr add_n_dd
@hx_done:
    stz side
    jmp @hit_wall

@hit_y:
    sta tile
    sty tx
    lda map_ptr+1
    sec
    sbc #>MAP
    sta mapy
    lda map_ptr
    asl
    rol mapy
    asl
    rol mapy
    bit negx
    bvs @hy_neg
    lda mapy
    sec
    sbc posY_hi
    bra @hy_n
@hy_neg:
    lda posY_hi
    sec
    sbc mapy
@hy_n:
    dec a
    bne @hy_mul
    lda sideYL
    sta rdL
    lda sideYH
    sta rdH
    bra @hy_done
@hy_mul:
    ldy ddyL
    sty m16L
    ldy ddyH
    sty m16H
    ldy sideYL
    sty p1
    ldy sideYH
    sty p2
    jsr add_n_dd
@hy_done:
    lda #1
    sta side

@hit_wall:
    ldy tx
    ldx mapy
    stx ty
    cpy prev_seen_x
    bne @do_seen
    cpx prev_seen_y
    beq @skip_seen
@do_seen:
    sty prev_seen_x
    stx prev_seen_y
    tya
    lsr
    lsr
    lsr
    ora seen_row_lo,x
    tax
    tya
    and #7
    tay
    lda SEEN,x
    ora bitmask8,y
    sta SEEN,x
@skip_seen:
    lda tile
    ldx cslot
    sta C_TILE,x
    lda rdL
    sta C_RDL,x
    lda rdH
    sta C_RDH,x
    ; Попередньо запакувати C_RIDX = clamp(1..255, (rdH<<4)|(rdL>>4)) для швидкої 8x8 проєкції!
    cmp #16
    bcc @ridx_ok
    lda #255
    bra @st_ridx
@ridx_ok:
    tay
    lda asl4_lut,y
    sta tmp
    lda rdL
    lsr
    lsr
    lsr
    lsr
    ora tmp
    bne @st_ridx
    lda #1
@st_ridx:
    sta C_RIDX,x
    lda side
    sta C_SIDE,x
    lda tx
    sta C_TX,x
    lda mapy
    sta C_TY,x
    lda tile
    cmp #T_DOOR
    bcs @chk_tcol_door
    lda C_RIDX,x
    cmp #92             ; 64 / cos(45°) = 90.5 (FAR_TEX = 64)
    bcs @done_ray_notex
    bra @do_tcol
@chk_tcol_door:
    lda C_RIDX,x
    cmp #115            ; 80 / cos(45°) = 113.1 (FAR_TEX_DOOR = 80)
    bcs @done_ray_notex
@do_tcol:
    jsr calc_wall_tcol_known
    ldx cslot
    sta C_TCOL,x
    rts
@done_ray_notex:
    lda #$FF
    sta C_TCOL,x
    rts

add_n_dd:
    sta zp_slo
    sta zp_shi
    eor #$FF
    sta zp_dlo
    sta zp_dhi
    ldy m16L
    beq @and_lo0
    sec
    lda (zp_slo),y
    sbc (zp_dlo),y
    tax
    lda (zp_shi),y
    sbc (zp_dhi),y
    tay
    txa
    clc
    adc p1
    sta rdL
    tya
    adc p2
    bra @and_hi
@and_lo0:
    lda p1
    sta rdL
    lda p2
@and_hi:
    ldy m16H
    beq @and_done
    cpy #1
    bne @and_himul
    clc
    adc zp_slo
    bra @and_done
@and_himul:
    sta rdH
    sec
    lda (zp_slo),y
    sbc (zp_dlo),y
    clc
    adc rdH
@and_done:
    sta rdH
    rts

; Обчислення стовпця текстури з коректним орієнтуванням (EXIT не дзеркалиться!)
calc_wall_tcol:
    lda ray_ang
    jsr calc_ang_quad
    sta negx
    txa
    jsr fold_ang64
    stx tmp2
calc_wall_tcol_known:
    lda rdL
    sta m16L
    lda rdH
    sta m16H
    lda side
    bne @ns_u
    lda #64
    sec
    sbc tmp2
    tax
    lda acos,x
    jsr zp_mul8x16
    bit negx
    bvs @yadd
    lda posY_lo
    clc
    adc p1
    bra @chk_flip_ew
@yadd:
    lda posY_lo
    sec
    sbc p1
@chk_flip_ew:
    lsr
    lsr
    lsr
    lsr
    sta tmp
    ; На західній грані (negx != 0) перевертаємо u, щоб текст читався зліва направо!
    bit negx
    bpl @pack_u_ready
    lda tmp
    eor #$0F
    sta tmp
    bra @pack_u_ready
@ns_u:
    ldx tmp2
    lda acos,x
    jsr zp_mul8x16
    bit negx
    bmi @xsub
    lda posX_lo
    clc
    adc p1
    bra @chk_flip_ns
@xsub:
    lda posX_lo
    sec
    sbc p1
@chk_flip_ns:
    lsr
    lsr
    lsr
    lsr
    sta tmp
    ; На південній грані (negy == 0, дивимось на +Y) перевертаємо u!
    bit negx
    bvs @pack_u_ready
    lda tmp
    eor #$0F
    sta tmp
@pack_u_ready:
    lda tile
    cmp #T_SECRET
    beq @tcol_sec
    bcc :+
    dec a               ; T_DOOR(6)->5->4, T_EXIT(7)->6->5
:   dec a
    bra @tcol_pk
@tcol_sec:
    lda #0              ; T_SECRET маскується під звичайну кам'яну стіну 1!
@tcol_pk:
    and #7
    tax
    lda asl4_lut,x
    ora tmp
    rts

; --- Проєкція стін C_*[cslot] -> COLS[ri] (8x8 fish для середніх/далеких!) ----
project_64_rays:
    stz ri
@l64:
    lda cache_base
    clc
    adc ri
    and #63
    sta cslot
    jsr project_one_ray
    inc ri
    lda ri
    cmp #RAYS
    bne @l64
    rts

project_32_rays:
    stz ri
@l32:
    lda cache_base
    clc
    adc ri
    and #63
    sta cslot
    jsr project_one_ray
    lda ri
    clc
    adc #2
    sta ri
    cmp #RAYS
    bne @l32
    rts

project_odd_32_rays:
    lda #1
    sta ri
@lo32:
    lda cache_base
    clc
    adc ri
    and #63
    sta cslot
    jsr project_one_ray
    lda ri
    clc
    adc #2
    sta ri
    cmp #(RAYS + 1)
    bcc @lo32
    rts

project_one_ray:
    ldy cslot
    lda C_TILE,y
    beq @miss_proj
    sta tile
    ; Якщо rdH == 0 (< 1 клітинки), використовуємо точне 8x16; інакше швидке 8x8 (вбудоване!)
    lda C_RDH,y
    beq @exact_close
    lda C_RIDX,y
    sta zp_slo
    sta zp_shi
    eor #$FF
    sta zp_dlo
    sta zp_dhi
    ldx ri
    ldy fish,x
    sec
    lda (zp_slo),y
    sbc (zp_dlo),y
    lda (zp_shi),y
    sbc (zp_dhi),y
    bne @have_idx
    lda #1
    bra @have_idx
@miss_proj:
    ldx ri
    lda #HORIZON
    sta TOP,x
    sta BOT,x
    lda #$FF
    sta CD,x
    rts
@exact_close:
    lda C_RDL,y
    sta m16L
    stz m16H
    ldx ri
    lda fish,x
    jsr zp_mul8x16
    lda p1
    lsr
    lsr
    lsr
    lsr
    bne @have_idx
    lda #1

@have_idx:
    sta idx
    tay
    ldx ri
    sta CD,x
    lda top_lut,y
    sta TOP,x
    lda bot_lut,y
    sta BOT,x
    ldx cslot
    lda C_SIDE,x
    bne @por_ns
    lda light_lut,y
    bra @por_st
@por_ns:
    lda light_lut_ns,y
@por_st:
    ldx ri
    sta LIGHT,x

    cpx #CENTER
    bne @chk_tcol
    lda tile
    sta hit_id
    ldy cslot
    lda C_TX,y
    sta hit_x
    lda C_TY,y
    sta hit_y
    lda idx
    sta hit_dist

@chk_tcol:
    lda idx
    cmp #FAR_TEX
    bcc @need_tcol
    cmp #FAR_TEX_DOOR
    bcs @proj_done
    lda tile
    cmp #T_DOOR
    bcc @proj_done
@need_tcol:
    ldy cslot
    lda C_TCOL,y
    cmp #$FF
    bne @have_tcol
    lda C_RDL,y
    sta rdL
    lda C_RDH,y
    sta rdH
    lda C_SIDE,y
    sta side
    lda p_angle
    sec
    sbc #(RAYS / 2)
    clc
    adc ri
    sta ray_ang
    jsr calc_wall_tcol
    ldy cslot
    sta C_TCOL,y
@have_tcol:
    ldx ri
    sta TCOL,x
@proj_done:
    rts

; ==============================================================================
; Рендер 3D стін:
;   - Run-length текстури через безмаскові RAM-скалери FLAT_SET (7 cyc) та FLAT_ORA (10 cyc)!
;   - Повне очищення лише [0..max_bot-1] та пряме копіювання підлоги [max_bot..55];
;   - Чіткі 1px темні ребра на кутах/дверях (БЕЗ хибних смуг на довгих похилих стінах!);
;   - Глобальний frame_min_top для пропуску порожньої стелі у ROWDIRT!
; ==============================================================================
render_view:
    lda #25             ; завжди покриває hit-confirm "X", puff (25..31) та приціл
    sta frame_min_top
    lda #31
    sta frame_max_bot

    stz bx
    stz col
    lda cache_base
    sta cslot
rv_byte_col:
    jsr check_refine_abort
    bcc :+
    rts
:
    ; Знайти min_bot, max_bot та оновити strip_min_top / frame_min_top у байтовій смузі bx
    ldx col
    lda half_res
    bne @bounds_32

    lda TOP,x
    cmp TOP+1,x
    bcc :+
    lda TOP+1,x
:   cmp TOP+2,x
    bcc :+
    lda TOP+2,x
:   cmp TOP+3,x
    bcc :+
    lda TOP+3,x
:   sta strip_min_top
    cmp frame_min_top
    bcs :+
    sta frame_min_top
:
    lda BOT,x
    sta min_bot
    sta max_bot
    lda BOT+1,x
    cmp min_bot
    bcs :+
    sta min_bot
:   cmp max_bot
    bcc :+
    sta max_bot
:   lda BOT+2,x
    cmp min_bot
    bcs :+
    sta min_bot
:   cmp max_bot
    bcc :+
    sta max_bot
:   lda BOT+3,x
    cmp min_bot
    bcs :+
    sta min_bot
:   cmp max_bot
    bcc :+
    sta max_bot
:   bra @clr_band

@bounds_32:
    lda TOP,x
    cmp TOP+2,x
    bcc :+
    lda TOP+2,x
:   sta strip_min_top
    cmp frame_min_top
    bcs :+
    sta frame_min_top
:
    lda BOT,x
    sta min_bot
    sta max_bot
    lda BOT+2,x
    cmp min_bot
    bcs :+
    sta min_bot
:   cmp max_bot
    bcc :+
    sta max_bot
:

@clr_band:
    lda max_bot
    cmp frame_max_bot
    bcc :+
    sta frame_max_bot
:   ; Обчислити strip_start = min(strip_min_top, PREV_STOP[bx], 25) та оновити PREV_STOP[bx]
    lda strip_min_top
    cmp #26
    bcc :+
    lda #25
:   ldy bx
    ldx PREV_STOP,y
    sta PREV_STOP,y
    stx tmp
    cmp tmp
    bcc :+
    lda tmp
:   sta strip_start

    ; Точний DSE: use_set=1 перезаписує [TOP[col]..BOT[col]-1], чистимо лише зовні!
    ldy col
    ldx strip_start
    lda TOP,y
    sta tmp
@clr1:
    cpx tmp
    bcs @clr1_dn
    stz strip,x
    inx
    bra @clr1
@clr1_dn:
    ldx BOT,y
@clr2:
    cpx max_bot
    bcs @draw_cols
    stz strip,x
    inx
    bra @clr2

@draw_cols:
    lda half_res
    bne @pair_32

    lda #1
    sta use_set         ; Ліва пара (0,1): SET (pair-merged якщо ідентичні!)
    stz nib
    jsr render_pair_64
    stz use_set         ; Права пара (2,3): ORA
    lda #1
    sta nib
    jsr render_pair_64
    bra @draw_floor

@pair_32:
    lda #1
    sta use_set
    stz nib
    jsr render_col_32
    inc col
    inc col
    lda cslot
    clc
    adc #2
    and #63
    sta cslot
    stz use_set
    lda #1
    sta nib
    jsr render_col_32
    inc col
    inc col
    lda cslot
    clc
    adc #2
    and #63
    sta cslot

@draw_floor:
    ; 1. Перехідна спідниця підлоги [min_bot .. max_bot-1] (лише 0..3 рядки на похилих стінах!)
    lda min_bot
    cmp max_bot
    bcs @pure_floor
    lda col
    sec
    sbc #4
    sta tmp             ; tmp = базовий col цієї смуги
    lda half_res
    bne @skirt_32

    ldy #0              ; r = 0..3
@sk64_r:
    tya
    clc
    adc tmp
    tax
    lda BOT,x
    cmp max_bot
    bcs @sk64_nx
    sta yy
    tya
    asl
    asl
    ora #3
    tax
    lda expand,x
    sta cmask           ; 2-бітна маска променя r ($C0, $30, $0C, $03)
    ldx yy
@sk64_y:
    lda bgbyte,x
    and cmask
    ora strip,x
    sta strip,x
    inx
    cpx max_bot
    bcc @sk64_y
@sk64_nx:
    iny
    cpy #4
    bne @sk64_r
    bra @pure_floor

@skirt_32:
    ldx tmp
    lda BOT,x
    cmp max_bot
    bcs @sk32_r2
    tax
@sk32_y0:
    lda bgbyte,x
    and #$F0
    ora strip,x
    sta strip,x
    inx
    cpx max_bot
    bcc @sk32_y0
@sk32_r2:
    ldx tmp
    lda BOT+2,x
    cmp max_bot
    bcs @pure_floor
    tax
@sk32_y2:
    lda bgbyte,x
    and #$0F
    ora strip,x
    sta strip,x
    inx
    cpx max_bot
    bcc @sk32_y2

@pure_floor:
    ; 2. Чиста підлога [max_bot .. VIEW_H-1] — напряму в FB + r*16, x!
    lda max_bot
    cmp #VIEW_H
    bcs render_flush_strip
    sec
    sbc #HORIZON
    tay
    lda flr_lo,y
    sta zp_jmp+1
    lda flr_hi,y
    sta zp_jmp+2
    ldx bx
    lda #$88
    jmp zp_jmp

render_flush_strip:
    lda max_bot
    cmp #VIEW_H
    bcs @fls_nopatch
    tay
    lda FLS_LO,y
    sta patch_ptr
    lda FLS_HI,y
    sta patch_ptr+1
    lda #$60
    sta (patch_ptr)
@fls_nopatch:
    ldy strip_start
    lda FLS_LO,y
    sta zp_jmp+1
    lda FLS_HI,y
    sta zp_jmp+2
    ldy bx
    jsr zp_jmp
    lda max_bot
    cmp #VIEW_H
    bcs @fls_done
    lda #$A5            ; lda strip (ZP)
    sta (patch_ptr)
@fls_done:
    inc bx
    lda bx
    cmp #16
    beq @rv_done
    jmp rv_byte_col
@rv_done:
    rts

; --- Один 64-променевий стовпець стіни (RLE-текстура через FLAT_SET/FLAT_ORA) -
render_col_64:
    ldx col
    lda BOT,x
    sta bot_y
    lda TOP,x
    sta top_y
    lda top_y
    cmp bot_y
    bcc :+
    rts
:   ldy cslot
    lda C_TILE,y
    sta tile
    lda col
    and #3
    sta tmp             ; tmp = col & 3
    jsr compute_eff_light
    ldy tile
    cpy #T_DOOR
    bcc :+
    jsr boost_door_light
:   sta gy
    asl
    asl
    ora tmp
    tay
    lda dith_y0,y
    sta z_litBD+0
    lda dith_y1,y
    sta z_litBD+1
    lda dith_y2,y
    sta z_litBD+2
    lda dith_y3,y
    sta z_litBD+3

    ldy CD,x
    lda tile
    cmp #T_DOOR
    beq @door_detail64
    cpy #FAR_TEX
    bcc @goto_tex64
    cmp #T_EXIT
    bne @goto_flat64
    cpy #FAR_TEX_DOOR
    bcs @far_exit64
@goto_tex64:
    jmp @tex64
@goto_flat64:
    jmp @flat64
@door_detail64:
    cpy #DOOR_DETAIL_DEPTH
    bcc @goto_tex64
@far_door64:
    ldy tmp
    lda col64_mask,y
    jsr setup_far_door_lit
    jmp @flat64
@far_exit64:
    ldy tmp
    lda col64_mask,y
    jsr setup_far_exit_lit
    jmp @flat64
@tex64:
    ; Build the shaded recess and a separate bevel from ambient light.
    lda gy
    sec
    sbc #WALL_RECESS
    bcs :+
    lda #0
:   asl
    asl
    ora tmp
    tay
    lda dith_y0,y
    sta z_litBD+4
    lda dith_y1,y
    sta z_litBD+5
    lda dith_y2,y
    sta z_litBD+6
    lda dith_y3,y
    sta z_litBD+7
    lda gy
    sec
    sbc #WALL_BEVEL
    bcs :+
    lda #0
:   asl
    asl
    ora tmp
    tay
    lda dith_y0,y
    sta z_litBD+8
    lda dith_y1,y
    sta z_litBD+9
    lda dith_y2,y
    sta z_litBD+10
    lda dith_y3,y
    sta z_litBD+11

    lda col
    beq :+
    jsr edge_fuse_64_tex
:   ldx col
    ldy CD,x
    lda v0_hi,y
    sta vH
    ldy TCOL,x
    lda tex_col_lo,y
    sta tex_ptr
    lda tex_col_hi,y
    sta tex_ptr+1
    jsr run_tex_scaler
    bra @rim64

@flat64:
    lda col
    beq :+
    jsr edge_fuse_64_4
:   jsr call_flat_span

@rim64:
    ldy tmp
    ldx top_y
    beq @no_top64
    lda strip,x
    ora col64_mask,y
    sta strip,x
@no_top64:
    ldx bot_y
    cpx #VIEW_H
    bcs @done64
    dex
    cpx top_y
    beq @done64
    lda strip,x
    and jamb64_inv,y
    sta strip,x
@done64:
    rts

; --- Парно-злитий 64-променевий рендер (1 виклик render_col_32 для ідентичних пар!) -
render_pair_64:
    ldx col
    lda TOP,x
    cmp TOP+1,x
    bne @rp_split_tr
    lda BOT,x
    cmp BOT+1,x
    bne @rp_split_tr
    lda LIGHT,x
    cmp LIGHT+1,x
    bne @rp_split_tr
    ldy cslot
    tya
    inc a
    and #63
    tax
    lda C_TILE,y
    cmp C_TILE,x
    bne @rp_split_tr
    cmp #T_EXIT
    beq @rp_split_tr    ; Preserve the exit sign at full horizontal sampling.
    lda C_SIDE,y
    cmp C_SIDE,x
    bne @rp_split_tr
    cmp #0
    bne @rp_ns
    lda C_TX,y
    cmp C_TX,x
    bne @rp_split_tr
    bra @rp_tex_chk
@rp_split_tr:
    jmp @rp_split
@rp_ns:
    lda C_TY,y
    cmp C_TY,x
    bne @rp_split_tr
@rp_tex_chk:
    ldx col
    lda C_TILE,y
    cmp #T_DOOR
    bcs @rp_chk_door_f
    lda CD,x
    cmp #FAR_TEX
    bcc @rp_tex_pair
    lda CD+1,x
    cmp #FAR_TEX
    bcs @rp_merge
    bra @rp_split
@rp_chk_door_f:
    lda CD,x
    cmp #DOOR_DETAIL_DEPTH
    bcc @rp_tex_pair
    lda CD+1,x
    cmp #DOOR_DETAIL_DEPTH
    bcs @rp_merge
    bra @rp_split
@rp_tex_pair:
    lda TOP,x
    bne @rp_chk_tcol
    lda CD,x
    cmp CD+1,x
    bne @rp_split
@rp_chk_tcol:
    lda TCOL,x
    cmp TCOL+1,x
    bne @rp_split
@rp_merge:
    jsr render_col_32
    inc col
    inc col
    lda cslot
    clc
    adc #2
    and #63
    sta cslot
    rts
@rp_split:
    jsr render_col_64
    inc col
    inc cslot
    lda cslot
    and #63
    sta cslot
    stz use_set
    jsr render_col_64
    inc col
    inc cslot
    lda cslot
    and #63
    sta cslot
    rts

; --- Уніфікований 32-променевий / парно-злитий стовпець (текстури для близьких стін, дверей і виходу!) -
render_col_32:
    ldx col
    lda BOT,x
    sta bot_y
    lda TOP,x
    sta top_y
    cmp bot_y
    bcc :+
    rts
:   ldy cslot
    lda C_TILE,y
    sta tile
    lda LIGHT,x
    ldy muzzle
    cpy #1
    bne :+
    jsr compute_eff_light_muz
:   ldy tile
    cpy #T_DOOR
    bcc :+
    jsr boost_door_light
:   sta gy

    ldy CD,x
    lda tile
    cmp #T_DOOR
    bcs @chk_door_tex32
    cpy #FAR_TEX
    bcc @tex32
    bra @flat_wall32
@chk_door_tex32:
    cmp #T_DOOR
    bne @exit_detail32
    cpy #DOOR_DETAIL_DEPTH
    bcc @tex32
    bra @far_door32
@exit_detail32:
    cpy #FAR_TEX_DOOR
    bcc @tex32
    ldy nib
    lda col32_mask,y
    jsr setup_far_exit_lit
    bra @flat32
@far_door32:
    ldy nib
    lda col32_mask,y
    jsr setup_far_door_lit
    bra @flat32
@flat_wall32:
    lda gy
    asl
    ora nib
    tay
    lda dith32_y0,y
    sta z_litBD+0
    lda dith32_y1,y
    sta z_litBD+1
    lda dith32_y2,y
    sta z_litBD+2
    lda dith32_y3,y
    sta z_litBD+3
@flat32:
    lda col
    beq :+
    jsr edge_fuse_32_4
:   jsr call_flat_span
    bra @rim32

@tex32:
    lda gy
    asl
    ora nib
    tay
    lda dith32_y0,y
    sta z_litBD+0
    lda dith32_y1,y
    sta z_litBD+1
    lda dith32_y2,y
    sta z_litBD+2
    lda dith32_y3,y
    sta z_litBD+3
    lda gy
    sec
    sbc #WALL_RECESS
    bcs :+
    lda #0
:   asl
    ora nib
    tay
    lda dith32_y0,y
    sta z_litBD+4
    lda dith32_y1,y
    sta z_litBD+5
    lda dith32_y2,y
    sta z_litBD+6
    lda dith32_y3,y
    sta z_litBD+7
    lda gy
    sec
    sbc #WALL_BEVEL
    bcs :+
    lda #0
:   asl
    ora nib
    tay
    lda dith32_y0,y
    sta z_litBD+8
    lda dith32_y1,y
    sta z_litBD+9
    lda dith32_y2,y
    sta z_litBD+10
    lda dith32_y3,y
    sta z_litBD+11

    lda col
    beq :+
    jsr edge_fuse_32_tex
:   ldx col
    ldy CD,x
    lda v0_hi,y
    sta vH
    ldy TCOL,x
    lda tex_col_lo,y
    sta tex_ptr
    lda tex_col_hi,y
    sta tex_ptr+1
    jsr run_tex_scaler

@rim32:
    ldy nib
    ldx top_y
    beq @no_top32
    lda strip,x
    ora col32_mask,y
    sta strip,x
@no_top32:
    ldx bot_y
    cpx #VIEW_H
    bcs @done32
    dex
    cpx top_y
    beq @done32
    lda strip,x
    and col32_inv,y
    sta strip,x
@done32:
    rts

check_wall_edge_32:
    ldx cslot
    txa
    ldy half_res
    beq @ed32_s1
    sec
    sbc #2
    bra @ed32_m
@ed32_s1:
    dec a
@ed32_m:
    and #63
    tay
    jmp check_wall_edge_xy

edge_fuse_64_4:
    ldx cslot
    txa
    dec a
    and #63
    tay
    jsr check_wall_edge_xy
    bne :+
    rts
:   ldy tmp
    cmp #2
    beq @ef64_j4
    lda gy
    cmp #6
    bcc @ef64_b4
    lda left_px_inv,y
    bra apply_edge_zlit4_and
@ef64_b4:
    lda left_px_pos,y
    bra apply_edge_zlit4_ora
@ef64_j4:
    lda jamb64_inv,y
    bra apply_edge_zlit4_and

edge_fuse_64_tex:
    ldx cslot
    txa
    dec a
    and #63
    tay
    jsr check_wall_edge_xy
    bne :+
    rts
:   ldy tmp
    cmp #2
    beq @ef64_j8
    lda gy
    cmp #6
    bcc @ef64_b8
    lda left_px_inv,y
    bra apply_edge_zlit_tex_and
@ef64_b8:
    lda left_px_pos,y
    bra apply_edge_zlit_tex_ora
@ef64_j8:
    lda jamb64_inv,y
    bra apply_edge_zlit_tex_and

edge_fuse_32_4:
    jsr check_wall_edge_32
    beq _ef_dn
    ldy nib
    cmp #2
    beq @ef32_j4
    lda gy
    cmp #6
    bcc @ef32_b4
    lda left_px32_inv,y
    bra apply_edge_zlit4_and
@ef32_b4:
    lda left_px32_pos,y
    bra apply_edge_zlit4_ora
@ef32_j4:
    lda jamb32_inv,y
    bra apply_edge_zlit4_and

edge_fuse_32_tex:
    jsr check_wall_edge_32
    beq _ef_dn
    ldy nib
    cmp #2
    beq @ef32_j8
    lda gy
    cmp #6
    bcc @ef32_b8
    lda left_px32_inv,y
    bra apply_edge_zlit_tex_and
@ef32_b8:
    lda left_px32_pos,y
    bra apply_edge_zlit_tex_ora
@ef32_j8:
    lda jamb32_inv,y
    bra apply_edge_zlit_tex_and

apply_edge_zlit4_and:
    ldx #3
    bra _ae_and
apply_edge_zlit_tex_and:
    ldx #11
_ae_and:
    tay
    and z_litBD,x
    sta z_litBD,x
    tya
    dex
    bpl _ae_and
_ef_dn:
    rts

apply_edge_zlit4_ora:
    ldx #3
    bra _ae_ora
apply_edge_zlit_tex_ora:
    ldx #11
_ae_ora:
    tay
    ora z_litBD,x
    sta z_litBD,x
    tya
    dex
    bpl _ae_ora
    rts

; Вихід: A = 0 (немає ребра), 1 (кут стіни), 2 (одвірок дверей/виходу; T_SECRET=5 ігнорується!)
check_wall_edge_xy:
    lda C_TILE,x
    cmp C_TILE,y
    beq @same_tile
    cmp #T_DOOR
    bcs @yes_jamb
    lda C_TILE,y
    cmp #T_DOOR
    bcs @yes_jamb
@same_tile:
    lda C_SIDE,x
    cmp C_SIDE,y
    bne @yes_edge
    cmp #0
    bne @ed_ns
    lda C_TX,x
    cmp C_TX,y
    bne @yes_edge
    bra @no
@ed_ns:
    lda C_TY,x
    cmp C_TY,y
    bne @yes_edge
@no:
    lda #0
    rts
@yes_edge:
    lda #1
    rts
@yes_jamb:
    lda #2
    rts

boost_door_light:
    ldy tile
    cpy #T_DOOR
    bcc @bdl_done
    cpy #T_EXIT
    bne @bdl_add
    ldy exit_flipped
    beq @bdl_add
    lda #16
    rts
@bdl_add:
    clc
    adc #4
    cmp #17
    bcc @bdl_done
    lda #16
@bdl_done:
    rts

; Alternate solid shutter slats and open rows beyond the texture cutoff.
setup_far_door_lit:
    sta z_litBD+0
    stz z_litBD+1
    sta z_litBD+2
    stz z_litBD+3
    rts

; Keep the distant extraction marker solid and independent of timer phase.
setup_far_exit_lit:
    sta z_litBD+0
    sta z_litBD+1
    sta z_litBD+2
    sta z_litBD+3
    rts

; Each plane supplies up to eight carry decisions for one depth.
load_tex_schedule:
.repeat TEX_SCHEDULE_BYTES, plane
    lda texture_carries + plane * FAR_TEX_DOOR,y
    sta tex_schedule + plane
.endrepeat
    rts

; The regular wall columns take TOP and BOT directly from the CD tables.
; recast_center can update depth for aiming without reprojecting its span.
; Door animation has its own clipped scaler.
run_tex_scaler:
    ldx col
    ldy CD,x
    cpx #CENTER
    beq @generic
    cpy #COMPILED_WALL_DEPTHS
    bcs @generic
    lda use_set
    beq @try_ora
    lda compiled_set_hi,y
    beq @generic
    sta zp_jmp+2
    lda compiled_set_lo,y
    bra @compiled
@try_ora:
    lda compiled_ora_hi,y
    beq @generic
    sta zp_jmp+2
    lda compiled_ora_lo,y
@compiled:
    sta zp_jmp+1
    jmp zp_jmp
@generic:
    jsr load_tex_schedule
    ldy bot_y
    lda use_set
    beq @tex_ora
    cpy #VIEW_H
    bcs @tset_np
    lda TSET_LO,y
    sta patch_ptr
    lda TSET_HI,y
    sta patch_ptr+1
    lda #$60
    sta (patch_ptr)
@tset_np:
    ldy top_y
    lda TSET_LO,y
    sta zp_jmp+1
    lda TSET_HI,y
    sta zp_jmp+2
    ldy vH
    lda (tex_ptr),y
    tax
    jsr zp_jmp
    lda bot_y
    cmp #VIEW_H
    bcs @tset_dn
    lda #$B5            ; lda z_litBD,x (ZP,X)
    sta (patch_ptr)
@tset_dn:
    rts
@tex_ora:
    cpy #VIEW_H
    bcs @tora_np
    lda TORA_LO,y
    sta patch_ptr
    lda TORA_HI,y
    sta patch_ptr+1
    lda #$60
    sta (patch_ptr)
@tora_np:
    ldy top_y
    lda TORA_LO,y
    sta zp_jmp+1
    lda TORA_HI,y
    sta zp_jmp+2
    ldy vH
    lda (tex_ptr),y
    tax
    jsr zp_jmp
    lda bot_y
    cmp #VIEW_H
    bcs @tora_dn
    lda #$A5            ; lda strip (ZP)
    sta (patch_ptr)
@tora_dn:
    rts

; Симетричний плоский скалер у ROM (нуль патчингу, 29 тактів диспетчер!)
call_flat_span:
    ldy top_y
    lda use_set
    beq @use_ora
    lda fset_lo,y
    sta zp_jmp+1
    lda fset_hi,y
    sta zp_jmp+2
    jmp zp_jmp
@use_ora:
    lda fora_lo,y
    sta zp_jmp+1
    lda fora_hi,y
    sta zp_jmp+2
    jmp zp_jmp

calc_light_side:
    cmp #0
    bne @cls_ns
    lda light_lut,y
    rts
@cls_ns:
    lda light_lut_ns,y
    rts

compute_eff_light:
    lda LIGHT,x
    ldy muzzle
    cpy #1
    beq compute_eff_light_muz
    rts
compute_eff_light_muz:
    ldy weapon_id
    bne @muz_pistol
    ldy CD,x
    cpy #64             ; Дробовик: яскраво освітлює кімнату до 4 клітинок!
    bcs @ok
    clc
    adc #6
    bra @clamp
@muz_pistol:
    ldy CD,x
    cpy #24             ; Пістолет: слабка локальна іскра (1.5 клітинки)
    bcs @ok
    clc
    adc #2
@clamp:
    cmp #17
    bcc @ok
    lda #16
@ok:
    rts

; ==============================================================================
; 2D Camera-Space Billboard Engine (демони + загибель + аптечки + патрони):
;   - 0 зсувів по гранях клітинки, 0 сплющення на краях/кутах, 0 колізій C_SID!
;   - Точне Z-буферне відсікання по стовпцях CD[col] та сортування back-to-front!
; ==============================================================================
render_billboards:
    jsr project_billboards_only
    lda vis_cnt
    bne :+
    rts
:   ; Сортування вставками за спаданням VIS_CD (дальні малюємо першими, ближні поверх!)
    ldx #1
@sort_i:
    cpx vis_cnt
    bcs @draw_all
    lda VIS_CD,x
    sta bb_cd
    lda VIS_SX,x
    sta tmp
    lda VIS_HW,x
    sta tmp2
    lda VIS_TYPE,x
    sta bb_type
    txa
    tay                 ; Y = hole (1..vis_cnt-1)
@sort_j:
    cpy #0
    beq @sort_ins
    lda VIS_CD-1,y
    cmp bb_cd
    bcs @sort_ins
    sta VIS_CD,y
    lda VIS_SX-1,y
    sta VIS_SX,y
    lda VIS_HW-1,y
    sta VIS_HW,y
    lda VIS_TYPE-1,y
    sta VIS_TYPE,y
    dey
    bra @sort_j
@sort_ins:
    lda bb_cd
    sta VIS_CD,y
    lda tmp
    sta VIS_SX,y
    lda tmp2
    sta VIS_HW,y
    lda bb_type
    sta VIS_TYPE,y
    inx
    bra @sort_i

@draw_all:
    stz mob_idx         ; використаємо як індекс білборда 0..vis_cnt-1
@bb_lp:
    ldx mob_idx
    cpx vis_cnt
    bcc :+
    rts
:   lda VIS_CD,x
    sta bb_cd
    lda VIS_TYPE,x
    sta gidx            ; біт 7 = awake flag, біт 6 = attack telegraph
    and #$3F
    sta bb_type
    ldy VIS_HW,x
    lda u_step_lo,y
    sta usL
    lda u_step_hi,y
    sta usH
    ; Початкова координата U: (usH:usL) / 2 (еквівалентно fr=16 при кроці 32/2*hw)
    lsr
    sta uu
    lda usL
    ror
    sta fr
    ; Обчислити діапазон на екрані [left_raw .. right_raw] у системі sx+64 (64..127 -> 0..63)
    lda VIS_SX,x
    sec
    sbc VIS_HW,x
    sta tmp             ; tmp = left_raw
    lda VIS_SX,x
    clc
    adc VIS_HW,x
    sta tmp2            ; tmp2 = right_raw

    ; Ліве відсікання за O(кількість прихованих стовпців) без циклу віднімань!
    lda tmp
    cmp #64
    bcs @no_lclip
    lda #64
    sec
    sbc tmp
    sta cnt
@lskip:
    lda fr
    clc
    adc usL
    sta fr
    lda uu
    adc usH
    sta uu
    dec cnt
    bne @lskip
    stz bb_x0
    bra @chk_rclip
@no_lclip:
    sec
    sbc #64
    sta bb_x0

@chk_rclip:
    lda tmp2
    cmp #128
    bcc :+
    lda #127
:   sec
    sbc #64
    sta bb_x1

    ; Підготувати вертикальні межі білборда (для предметів 2, 3, 6 і трупів 8 -> pk_top_lut)
    ldy bb_cd
    lda bb_type
    cmp #2
    beq @pk_bounds
    cmp #3
    beq @pk_bounds
    cmp #6
    beq @pk_bounds
    cmp #8
    beq @pk_bounds
    stz bb_step2        ; вороги/фаєрболи: ЗАВЖДИ 2px роздільність (навіть у 32-ray русі!)
    lda spr_top_lut,y
    sta top_y
    lda sv0_lo,y
    sta tmp
    lda sv0_hi,y
    sta tmp2
    bra @got_vbounds
@pk_bounds:
    lda half_res
    sta bb_step2
    lda pk_top_lut,y
    sta top_y
    lda pk_v0_lo,y
    sta tmp
    lda pk_v0_hi,y
    sta tmp2
@got_vbounds:
    lda bot_lut,y
    sta bot_y
    bit gidx
    bpl @no_bob
    lda uptime_ticks
    and #16
    beq @no_bob
    lda top_y
    cmp #2
    bcc @no_bob
    dec top_y
    dec bot_y
@no_bob:
    lda top_y
    cmp bot_y
    bcc :+
    jmp @bb_next
:   ; Якщо bb_x0 > bb_x1 — пропустити білборд
    lda bb_x0
    cmp bb_x1
    bcc :+
    beq :+
    jmp @bb_next
:   ; У 4px режимі (лише предмети при half_res=1) вирівнюємо bb_x0 та подвоюємо usH:usL!
    lda bb_step2
    beq @prep_t
    lda bb_x0
    and #$FE
    sta bb_x0
    asl usL
    rol usH
@prep_t:
    lda bb_type
    asl
    asl
    asl
    asl
    sta bb_type         ; bb_type = type * 16 (база дзеркальної таблиці spr_col_lo/hi)

    ; Винесено з циклу: svstep; патч SPR_SCALER і ROWDIRT відкладено до 1-го видимого стовпця!
    ldy bb_cd
    lda svstep_lo,y
    sta vsL
    lda svstep_hi,y
    sta vsH
    stz bb_vis_drawn
    lda #<SPR_COL_BUF
    sta spr_ptr
    lda #>SPR_COL_BUF
    sta spr_ptr+1

    lda bb_x0
    sta col
@col_lp:
    lda col
    ldy half_res
    beq :+
    and #$FE
:   tax
    lda bb_cd
    cmp CD,x
    bcc :+
    jmp @next_col       ; за стіною!
:   ; Пропустити порожні прозорі краї спрайта (симетрія 0..15 / 31..16)
    lda uu
    and #31
    cmp #16
    bcc :+
    eor #$1F
:   ora bb_type
    tax
    lda spr_col_id,x
    cmp #$FF
    bne :+
    jmp @next_col
:   cmp prev_spr_col
    beq :+
    jsr unpack_spr_col_do
:

    lda bb_vis_drawn
    bne @vis_ready
    lda #1
    sta bb_vis_drawn
    lda top_y
    cmp frame_min_top
    bcs :+
    sta frame_min_top
:   lda bot_y
    cmp frame_max_bot
    bcc :+
    sta frame_max_bot
:   ldy bot_y
    cpy #VIEW_H
    bcs @vis_no_patch
    lda SPR_ELO,y
    sta patch_ptr
    lda SPR_EHI,y
    sta patch_ptr+1
    lda #$60
    sta (patch_ptr)
@vis_no_patch:
    ldy top_y
    lda SPR_ELO,y
    sta zp_jmp+1
    lda SPR_EHI,y
    sta zp_jmp+2
@vis_ready:

    ; Маска пікселів стовпця col у FB (байт col >> 2): 4px (bb_step2!=0) або 2px (bb_step2==0)
    lda col
    lsr
    lsr
    sta bx
    tay
    lda top_y
    cmp PREV_STOP,y
    bcs :+
    sta PREV_STOP,y
:   lda bb_step2
    beq @mask64
    lda col
    and #2
    bne @m32_lo
    lda #$F0
    sta cbright
    lda #$0F
    sta cmask
    bra @got_bb_m
@m32_lo:
    lda #$0F
    sta cbright
    lda #$F0
    sta cmask
    bra @got_bb_m
@mask64:
    lda col
    and #3
    asl
    asl
    ora #3
    tay
    lda expand,y
    sta cbright
    eor #$FF
    sta cmask
@got_bb_m:
    lda tmp
    sta vL
    lda tmp2
    sta vH
    ldx bx
    ldy vH
    clc
    jsr zp_jmp

    bit gidx
    bvc @next_col       ; біт 6 = 0 -> 0 витрат для звичайних спрайтів!
    lda uu
    and #31
    cmp #10
    bcc @next_col
    cmp #22
    bcs @next_col
    lda top_y
    clc
    adc bot_y
    lsr
    tax
    lda uu
    and #31
    cmp #13
    bcc @atk_narrow
    cmp #19
    bcs @atk_narrow
    txa
    sec
    sbc #3
    bcs :+
    lda #0
:   sta y_cur
    lda #7
    bra @atk_go
@atk_narrow:
    txa
    sec
    sbc #1
    bcs :+
    lda #0
:   sta y_cur
    lda #3
@atk_go:
    sta cnt
@atk_fl:
    lda y_cur
    cmp #VIEW_H
    bcs @next_col
    ldx bx
    jsr fb_row_ptr
    lda (ptr2)
    ora cbright
    sta (ptr2)
    inc y_cur
    dec cnt
    bne @atk_fl

@next_col:
    ; Константний O(1) крок текстури U через 8.8 фіксовану крапку (usH:usL)!
    lda fr
    clc
    adc usL
    sta fr
    lda uu
    adc usH
    sta uu
    lda col
    inc a
    ldy bb_step2
    beq :+
    inc a
:   sta col
    cmp bb_x1
    bcc @go_col
    beq @go_col
    lda bb_vis_drawn
    beq @bb_next
    lda bot_y
    cmp #VIEW_H
    bcs @bb_next
    lda #$B1            ; lda (spr_ptr),y
    sta (patch_ptr)
    bra @bb_next
@go_col:
    jmp @col_lp

@bb_next:
    inc mob_idx
    jmp @bb_lp

; --- Прозоре підняття засувки дверей поверх кімнати позаду (DOOR_* $1400..$14FF) ---
draw_rising_door:
    stz col
@drd_col:
    ldx col
    lda DOOR_CD,x
    cmp #$FF
    bne :+
    jmp @drd_next
:   sta idx             ; idx = cd дверей
    lda DOOR_TOP,x
    sta top_y
    lda DOOR_BOT,x
    sec
    sbc top_y
    bcs :+
    jmp @drd_next
:   lsr
    lsr                 ; q = height / 4
    ldy door_anim_step
    cpy #1
    beq @drd_s1
    cpy #2
    beq @drd_s2
    bra @drd_sadd       ; step 3 -> 1/4 висоти
@drd_s1:
    sta tmp
    asl
    adc tmp             ; step 1 -> 3/4 висоти
    bra @drd_sadd
@drd_s2:
    asl                 ; step 2 -> 2/4 висоти
@drd_sadd:
    clc
    adc top_y
    sta bot_y
    cmp top_y
    beq @drd_jnext
    bcs :+
@drd_jnext:
    jmp @drd_next
:   ; Розширити ROWDIRT межі
    lda top_y
    cmp frame_min_top
    bcs :+
    sta frame_min_top
:   lda bot_y
    cmp frame_max_bot
    bcc :+
    sta frame_max_bot
:   ; Освітлення дверей (light_lut[idx], -4 якщо side!=0, мін 2) + темний шов (l - 11)
    ldy idx
    lda door_anim_side
    jsr calc_light_side
    clc
    adc #4
    cmp #17
    bcc :+
    lda #16
:   sta gy
    lda col
    and #3
    sta tmp             ; tmp = col & 3
    lda gy
    jsr load_dith_y0
    lda gy
    sec
    sbc #WALL_RECESS
    bcs :+
    lda #0
:   jsr load_dith_y4
    lda gy
    sec
    sbc #WALL_BEVEL
    bcs :+
    lda #0
:   jsr load_dith_y8

    ; Маска 2px стовпця у FB
    lda tmp
    asl
    asl
    ora #3
    tay
    lda expand,y
    sta cbright
    eor #$FF
    sta cmask
    lda col
    lsr
    lsr
    sta bx

    ; Текстура дверей зі зсувом вгору на door_anim_step * 4
    ldy idx
    cpy #FAR_TEX_DOOR
    bcc :+
    ldy #(FAR_TEX_DOOR - 1)
:   lda v0_lo,y
    sta vL
    lda door_anim_step
    asl
    asl
    clc
    adc v0_hi,y
    cmp #16
    bcc :+
    lda #15
:   sta vH
    lda vstep_lo,y
    sta vsL
    ldx col
    ldy DOOR_TCOL,x
    lda tex_col_lo,y
    sta tex_ptr
    lda tex_col_hi,y
    sta tex_ptr+1

    lda top_y
    sta y_cur
    ldy vH
@drd_y:
    lda y_cur
    inc a
    cmp bot_y
    beq @drd_lip        ; останній рядок засувки — темна кромка!
    lda (tex_ptr),y
    sta tmp2            ; Texture tone selects one bank of four row phases.
    lda y_cur
    and #3
    clc
    adc tmp2
    tax
    lda z_litBD,x
    and cbright
    pha
    lda y_cur
    ldx bx
    jsr fb_row_ptr
    lda (ptr2)
    and cmask
    sta tmp2
    pla
    ora tmp2
    sta (ptr2)
    clc
    lda vL
    adc vsL
    sta vL
    bcc :+
    cpy #15
    bcs :+
    iny
:   inc y_cur
    lda y_cur
    cmp bot_y
    bcc @drd_y
    bra @drd_next
@drd_lip:
    lda y_cur
    ldx bx
    jsr fb_row_ptr
    lda (ptr2)
    and cmask
    sta (ptr2)
@drd_next:
    inc col
    lda col
    cmp #RAYS
    beq :+
    jmp @drd_col
:   rts

; Попередньо обчислити |cos|, |sin| та їхні знаки (для project_billboards_only і damage_player)
calc_cam_trig:
    ldx p_angle
    lda ucos,x
    bpl @ccos_p
    eor #$FF
    inc a
    sta cam_cos_abs
    lda #$80
    bra @ccos_s
@ccos_p:
    sta cam_cos_abs
    lda #0
@ccos_s:
    sta cam_cos_sgn
    lda cam_cos_abs
    sta x_slo
    sta x_shi
    eor #$FF
    sta x_dlo
    sta x_dhi
    txa
    sec
    sbc #64
    tax
    lda ucos,x
    bpl @csin_p
    eor #$FF
    inc a
    sta cam_sin_abs
    lda #$80
    bra @csin_s
@csin_p:
    sta cam_sin_abs
    lda #0
@csin_s:
    sta cam_sin_sgn
    lda cam_sin_abs
    sta y_slo
    sta y_shi
    eor #$FF
    sta y_dlo
    sta y_dhi
    rts

; Проєкція трупів (8), предметів (2,3,6), живих/гинучих/атакуючих ворогів і фаєрболу (7)
project_billboards_only:
    stz vis_cnt
    jsr calc_cam_trig
    lda sg_blast_mode
    beq :+
    jmp @proj_mobs
:

    ; 1. Трупи на підлозі (MOBST == 2 -> bb_type = 8, cnt = $FF щоб приціл не чіплявся!)
    ldx #0
@pc_lp:
    cpx mob_count
    bcs @proj_picks
    lda MOBX,x
    cmp #$FF
    beq @pc_nx
    lda MOBST,x
    cmp #2
    bne @pc_nx
    lda MOBX,x
    sta tx
    sec
    sbc posX_hi
    clc
    adc #8
    cmp #17
    bcs @pc_nx
    lda MOBY,x
    sta ty
    sec
    sbc posY_hi
    clc
    adc #8
    cmp #17
    bcs @pc_nx
    lda #8
    sta bb_type
    lda #$FF
    sta cnt
    lda #$80
    sta dxl
    sta dyl
    phx
    jsr project_one_entity_frac
    plx
@pc_nx:
    inx
    bra @pc_lp

@proj_picks:
    ; 2. Предмети на підлозі (PICKT: 2->2 Medkit, 3->3 Ammo, 4->6 Armor)
    ldx #0
@pp_lp:
    cpx pick_count
    bcs @proj_mobs
    lda PICKX,x
    cmp #$FF
    beq @pp_nx
    sta tx
    sec
    sbc posX_hi
    clc
    adc #8
    cmp #17
    bcs @pp_nx
    lda PICKY,x
    sta ty
    sec
    sbc posY_hi
    clc
    adc #8
    cmp #17
    bcs @pp_nx
    lda PICKT,x
    cmp #4
    bne :+
    lda #6
:   sta bb_type
    lda #$FF
    sta cnt             ; не ворог
    lda #$80
    sta dxl
    sta dyl
    lda vis_cnt
    pha
    phx
    jsr project_one_entity_frac
    plx
    pla
    cmp vis_cnt
    beq @pp_nx
    ldy vis_cnt
    dey
    lda VIS_SX,y
    cmp #64
    bcc @pp_nx
    cmp #128
    bcs @pp_nx
    sec
    sbc #64
    phx
    ldx half_res
    beq :+
    and #$FE
:   tax
    lda VIS_CD,y
    cmp CD,x
    bcs @pp_popx
    jsr mark_seen_tx_ty
@pp_popx:
    plx
@pp_nx:
    inx
    bra @pp_lp

@proj_mobs:
    ; 3. Живі / гинучі / атакуючі вороги (MOBX/MOBY + MOBTYPE: 0->0 Pinky, 1->4 Zombie, 2->5 Imp, або 1=Death)
    ldx #0
@pm_lp:
    cpx mob_count
    bcs @proj_fb
    lda MOBX,x
    cmp #$FF
    beq @pm_nx
    lda MOBST,x
    cmp #2
    beq @pm_nx          ; труп вже спроєктовано у проході 1!
    lda MOBX,x
    sec
    sbc posX_hi
    clc
    adc #9
    cmp #19
    bcs @pm_nx
    lda MOBY,x
    sec
    sbc posY_hi
    clc
    adc #9
    cmp #19
    bcs @pm_nx
    lda MOBST,x
    cmp #1
    beq @pm_death
    ldy MOBTYPE,x
    lda mob_spr_map,y
    ldy MOBALERT,x
    beq :+
    ora #$80            ; біт 7 = ворог прокинувся (awake vertical bob!)
:   ldy MOBST,x
    cpy #3
    bne @pm_go
    ora #$40            ; біт 6 = спалах атаки ворога!
    bra @pm_go
@pm_death:
    lda #1
@pm_go:
    sta bb_type
    stx cnt             ; зберегти індекс ворога
    ldy MOB_OX,x
    lda MOBX,x
    clc
    adc glide_dhi,y
    sta tx
    lda glide_lo,y
    sta dxl
    ldy MOB_OY,x
    lda MOBY,x
    clc
    adc glide_dhi,y
    sta ty
    lda glide_lo,y
    sta dyl
    jsr project_one_entity_frac
    ldx cnt
@pm_nx:
    inx
    bra @pm_lp

@proj_fb:
    lda sg_blast_mode
    bne @p_done
    ; 3. Активна вогняна куля Імпа (bb_type = 7)
    lda fb_active
    beq @p_done
    lda fb_x_hi
    sta tx
    lda fb_y_hi
    sta ty
    lda fb_x_lo
    sta dxl
    lda fb_y_lo
    sta dyl
    lda #7
    sta bb_type
    lda #$FF
    sta cnt
    jsr project_one_entity_frac
@p_done:
    rts

; Вхід: (tx.dxl, ty.dyl) = координати сутності, bb_type (0..7), cnt = індекс ворога або $FF
project_one_entity_frac:
    lda vis_cnt
    cmp #MAX_VIS
    bcc :+
    rts
:   ; dx = (tx.dxl) - (posX_hi.posX_lo), відсікаємо якщо |dx| >= 8 клітинок
    lda dxl
    sec
    sbc posX_lo
    sta dxl
    lda tx
    sbc posX_hi
    sta dxh
    ; Перевірка |dxh| < 8 (знаково: dxh у [-8..+7])
    clc
    adc #8
    cmp #16
    bcc :+
    rts
:   ; Перевести 8.8 у знаковий 4.4 (1 байт bb_dx4 = (dxh << 4) | (dxl >> 4))
    lda dxh
    asl
    asl
    asl
    asl
    sta tmp
    lda dxl
    lsr
    lsr
    lsr
    lsr
    ora tmp
    sta bb_dx4

    ; dy = (ty.dyl) - (posY_hi.posY_lo)
    lda dyl
    sec
    sbc posY_lo
    sta dyl
    lda ty
    sbc posY_hi
    sta dyh
    clc
    adc #8
    cmp #16
    bcc :+
    rts
:   lda dyh
    asl
    asl
    asl
    asl
    sta tmp
    lda dyl
    lsr
    lsr
    lsr
    lsr
    ora tmp
    sta bb_dy4

    ; |bb_dx4| -> candl, sgn -> candh; |bb_dy4| -> dxl, sgn -> dyl (один раз!)
    lda bb_dx4
    bpl @dx4_p
    eor #$FF
    inc a
    sta candl
    lda #$80
    bra @dx4_s
@dx4_p:
    sta candl
    lda #0
@dx4_s:
    sta candh
    lda bb_dy4
    bpl @dy4_p
    eor #$FF
    inc a
    sta dxl
    lda #$80
    bra @dy4_s
@dy4_p:
    sta dxl
    lda #0
@dy4_s:
    sta dyl

    ; cz = (bb_dx4 * ucos[p_angle] + bb_dy4 * ucos[p_angle-64]) >> 7
    ldy candl
    lda candh
    eor cam_cos_sgn
    tax
    jsr smul_cam_cos
    lda p1
    sta bb_czL
    lda p2
    sta bb_czH

    ldy dxl
    lda dyl
    eor cam_sin_sgn
    tax
    jsr smul_cam_sin
    lda bb_czL
    clc
    adc p1
    sta bb_czL
    lda bb_czH
    adc p2
    sta bb_czH
    bpl :+
    rts                 ; позаду камери!
:   lda bb_czL
    asl
    lda bb_czH
    rol                 ; A = cz у 1/16 клітинки (CD!)
    cmp #4
    bcs :+
    rts
:   cmp #181
    bcc :+
    rts
:   sta bb_cd
    ; Для предметів (2, 3, 6) і трупів (8): near-clip при dist < 0.44 та far-clip < 128
    lda bb_type
    cmp #2
    beq @chk_pk_cd
    cmp #3
    beq @chk_pk_cd
    cmp #6
    beq @chk_pk_cd
    cmp #8
    bne @calc_cx
@chk_pk_cd:
    lda bb_cd
    cmp #7
    bcc @off_pk
    cmp #128
    bcc @calc_cx
@off_pk:
    rts

@calc_cx:
    ; cx = (bb_dy4 * ucos[p_angle] - bb_dx4 * ucos[p_angle-64]) >> 7
    ldy dxl
    lda dyl
    eor cam_cos_sgn
    tax
    jsr smul_cam_cos
    lda p1
    sta bb_cxL
    lda p2
    sta bb_cxH

    ldy candl
    lda candh
    eor cam_sin_sgn
    tax
    jsr smul_cam_sin
    lda bb_cxL
    sec
    sbc p1
    sta bb_cxL
    lda bb_cxH
    sbc p2
    sta bb_cxH

    ; Знак та модуль |cx| у 4.4
    stz tmp2            ; 0 = праворуч (+), 1 = ліворуч (-)
    lda bb_cxH
    bpl @cx_pos
    inc tmp2
    sec
    lda #0
    sbc bb_cxL
    sta bb_cxL
    lda #0
    sbc bb_cxH
    sta bb_cxH
@cx_pos:
    lda bb_cxL
    asl
    lda bb_cxH
    rol                 ; A = |cx| (1/16 клітинки)
    ; sx_off = (|cx| * inv_cd[bb_cd]) >> 8 (inv_cd_hi == 0 при bb_cd >= 33)
    ldy bb_cd
    ldx inv_cd_lo,y
    stx m16L
    ldx #0
    cpy #33
    bcs :+
    ldx inv_cd_hi,y
:   stx m16H
    jsr zp_mul8x16
    lda p2
    beq :+
    rts
:   lda p1
    cmp #64
    bcc :+
    rts
:
    ; VIS_SX = tmp2 ? (96 - p1) : (96 + p1)
    ldy tmp2
    bne @sx_left
    clc
    adc #96
    bra @got_sx
@sx_left:
    lda #96
    sec
    sbc p1
@got_sx:
    sta tmp             ; tmp = sx + 64
    ldy bb_cd
    lda spr_hw_lut,y
    sta tmp2            ; tmp2 = hw
    ; Перевірка перетину з екраном [64..127]
    lda tmp
    clc
    adc tmp2
    cmp #64
    bcs :+
    rts
:   lda tmp
    sec
    sbc tmp2
    cmp #128
    bcc :+
    rts
:

    ; Додати в VIS_*
    ldx vis_cnt
    lda bb_cd
    sta VIS_CD,x
    lda tmp
    sta VIS_SX,x
    lda tmp2
    sta VIS_HW,x
    lda bb_type
    sta VIS_TYPE,x
    inc vis_cnt

    ; Якщо це ворог (cnt != $FF) і перекриває прицільний конус (Shotgun 91..101 / Pistol 95..97) перед стіною!
    lda cnt
    bmi @off_scr
    lda weapon_id
    bne @cone_pistol
    lda #91
    sta p1
    lda #101
    bra @cone_ready
@cone_pistol:
    lda #95
    sta p1
    lda #97
@cone_ready:
    sta p2
    lda tmp
    sec
    sbc tmp2
    cmp p2              ; left <= cone_r?
    beq :+
    bcs @off_scr
:   cmp p1
    bcs :+
    lda p1
:   sec
    sbc #64
    sta dxl             ; ov_l = max(left, cone_l) - 64
    lda tmp
    clc
    adc tmp2
    cmp p1              ; right >= cone_l?
    bcc @off_scr
    cmp p2
    bcc :+
    lda p2
:   sec
    sbc #64
    sta dxh             ; ov_r = min(right, cone_r) - 64
    ldx dxl
@aim_occ_lp:
    txa
    ldy half_res
    beq :+
    and #$FE
:   tay
    lda bb_cd
    cmp CD,y            ; чистий приціл перед стіною на цьому перекритому промені?
    bcc @aim_vis
    inx
    cpx dxh
    bcc @aim_occ_lp
    beq @aim_occ_lp
    bra @off_scr
@aim_vis:
    lda sg_blast_mode
    beq :+
    jmp shotgun_apply_hit
:   ; Якщо вже є інший демон на прицілі, беремо ближчого!
    lda hit_id
    cmp #T_DEMON
    bne @set_dem_hit
    lda bb_cd
    cmp hit_dist
    bcs @off_scr
@set_dem_hit:
    lda #T_DEMON
    sta hit_id
    lda bb_cd
    sta hit_dist
    lda cnt
    sta hit_mob_idx
@off_scr:
    rts

; Знакове 8x8 з попередньо завантаженими x_slo..dhi (cos) або y_slo..dhi (sin): Y=|val|, X=знак
smul_cam_cos:
    cpy #0
    beq _sc_zero
    lda x_slo
    beq _sc_zero
    sec
    lda (x_slo),y
    sbc (x_dlo),y
    sta p1
    lda (x_shi),y
    sbc (x_dhi),y
    sta p2
    txa
    bpl @scc_dn
    sec
    lda #0
    sbc p1
    sta p1
    lda #0
    sbc p2
    sta p2
@scc_dn:
    rts

smul_cam_sin:
    cpy #0
    beq _sc_zero
    lda y_slo
    beq _sc_zero
    sec
    lda (y_slo),y
    sbc (y_dlo),y
    sta p1
    lda (y_shi),y
    sbc (y_dhi),y
    sta p2
    txa
    bpl @scs_dn
    sec
    lda #0
    sbc p1
    sta p1
    lda #0
    sbc p2
    sta p2
@scs_dn:
    rts
_sc_zero:
    stz p1
    stz p2
    rts

; Знакове 8x8 з попередньо обчисленим |trig|=Y та знаком X ($00/$80) -> (p2:p1)
smul_cam:
    cpy #0
    beq @sc_zero
    cmp #0
    beq @sc_zero
    bpl @sc_apos
    eor #$FF
    inc a
    pha
    txa
    eor #$80
    sta tmp
    pla
    bra @sc_mul
@sc_apos:
    stx tmp
@sc_mul:
    sta zp_slo
    sta zp_shi
    eor #$FF
    sta zp_dlo
    sta zp_dhi
    sec
    lda (zp_slo),y
    sbc (zp_dlo),y
    sta p1
    lda (zp_shi),y
    sbc (zp_dhi),y
    sta p2
    bit tmp
    bpl @sc_done
    sec
    lda #0
    sbc p1
    sta p1
    lda #0
    sbc p2
    sta p2
@sc_done:
    rts
@sc_zero:
    stz p1
    stz p2
    rts

; --- Зброя (Shotgun з pump-reload або Pistol) + приціл / hit-confirm "X" ---
draw_weapon:
    lda muzzle
    cmp prev_muzzle
    bne @muz_ch
    lda weapon_id
    cmp prev_draw_weap
    beq @no_muz_ch
@muz_ch:
    lda muzzle
    sta prev_muzzle
    lda weapon_id
    sta prev_draw_weap
    lda #VIEW_H
    sta frame_max_bot
@no_muz_ch:
    jsr mark_view_dirt

    lda weapon_id
    bne @draw_pistol
    lda muzzle
    beq @sg_idle
    cmp #2
    beq @sg_pump
    ; Shotgun Frame 1: важка віддача +5px + великий 48x12 ORA-спалах!
    lda #1
    jsr blit_weap_idx
    lda #<sg_flash_pic
    sta ptr
    lda #>sg_flash_pic
    sta ptr+1
    lda #29
    sta gy
    lda #sg_flash_ROWS
    sta cnt
    lda #5              ; bx = 5, width = 6 B (48 px)
    ldx #6
    jsr blit_ora
    jmp @post_flash
@sg_idle:
    jsr blit_idle_shotgun
    jmp @cross
@sg_pump:
    lda #2
    jsr blit_weap_idx
    jmp @cross

@draw_pistol:
    lda muzzle
    bne @pistol_recoil
    jsr blit_idle_pistol
    jmp @cross
@pistol_recoil:
    lda #4
    jsr blit_weap_idx

    lda #<pflash_pic
    sta ptr
    lda #>pflash_pic
    sta ptr+1
    lda #36
    sta gy
    lda #pflash_ROWS
    sta cnt
    lda #7              ; bx = 7, width = 2 B (16 px)
    ldx #2
    jsr blit_ora

@post_flash:
    lda hit_confirm
    bne @draw_hit_x
    lda puff_on
    beq @w_done
    lda #<(FB + 25 * 16 + 7)
    sta ptr2
    lda #>(FB + 25 * 16 + 7)
    sta ptr2+1
    lda weapon_id
    bne @puff_pistol
    lda #<sg_puff_masks
    sta ptr3
    lda #>sg_puff_masks
    bra @puff_go
@puff_pistol:
    lda #<puff_masks
    sta ptr3
    lda #>puff_masks
@puff_go:
    sta ptr3+1
    bra apply_fb_masks
@draw_hit_x:
    lda #<(FB + 25 * 16 + 7)
    sta ptr2
    lda #>(FB + 25 * 16 + 7)
    sta ptr2+1
    lda #<hit_x_masks
    sta ptr3
    lda #>hit_x_masks
    sta ptr3+1
    bra apply_fb_masks
@w_done:
    rts

@cross:
    lda #<(FB + 26 * 16 + 7)    ; рядки 26..30, байти 7 (x=56..63) і 8 (x=64..71)
    sta ptr2
    lda #>(FB + 26 * 16 + 7)
    sta ptr2+1

    lda hit_id
    cmp #T_DEMON
    beq @cross_demon

    lda hit_dist
    cmp #DOOR_RANGE
    bcs @cross_std
    lda hit_id
    cmp #T_DOOR
    beq @cross_use
    cmp #T_EXIT
    beq @cross_use

@cross_std:
    lda weapon_id
    bne @cross_std_p
    lda #<cross_sg_std_masks
    sta ptr3
    lda #>cross_sg_std_masks
    sta ptr3+1
    bra apply_fb_masks
@cross_std_p:
    lda #<cross_std_masks
    sta ptr3
    lda #>cross_std_masks
    sta ptr3+1
    bra apply_fb_masks

@cross_demon:
    lda weapon_id
    bne @cross_dem_p
    lda #<cross_sg_dem_masks
    sta ptr3
    lda #>cross_sg_dem_masks
    sta ptr3+1
    bra apply_fb_masks
@cross_dem_p:
    lda #<cross_dem_masks
    sta ptr3
    lda #>cross_dem_masks
    sta ptr3+1
    bra apply_fb_masks

@cross_use:
    lda #<cross_use_masks
    sta ptr3
    lda #>cross_use_masks
    sta ptr3+1

apply_fb_masks:
    stz gidx
@af_lp:
    ldy gidx
    lda (ptr3),y
    cmp #$FF
    beq @af_dn
    sta tmp
    iny
    lda (ptr3),y
    sta tmp2
    iny
    lda (ptr3),y
    iny
    sty gidx
    ldy tmp
    sta cnt
    lda (ptr2),y
    and tmp2
    ora cnt
    sta (ptr2),y
    bra @af_lp
@af_dn:
    rts

puff_masks:
    .byte 0, $FE, $00,  1, $3F, $80,  16, $FF, $01,  17, $1F, $C0,  32, $FE, $00,  33, $3F, $80,  $FF
sg_puff_masks:
    .byte  0, $CF, $10,   1, $EC, $00
    .byte 16, $AE, $41,  17, $3B, $84
    .byte 32, $EE, $00,  33, $1B, $C0
    .byte 48, $FA, $00,  49, $CF, $20
    .byte 64, $EB, $04,  65, $DE, $00,  $FF
hit_x_masks:
    .byte  0, $E3, $08,   1, $C7, $10
    .byte 16, $F1, $04,  17, $8F, $20
    .byte 32, $F8, $02,  33, $1F, $40
    .byte 64, $F8, $02,  65, $1F, $40
    .byte 80, $F1, $04,  81, $8F, $20
    .byte 96, $E3, $08,  97, $C7, $10,  $FF
cross_std_masks:
    .byte 0, $FE, $00,  1, $3F, $00
    .byte 16, $FC, $00, 17, $1F, $80
    .byte 32, $FC, $01, 33, $1F, $40
    .byte 48, $FC, $00, 49, $1F, $80
    .byte 64, $FE, $00, 65, $3F, $00,  $FF
cross_dem_masks:
    .byte 0, $F0, $00,  1, $0F, $00
    .byte 16, $F0, $06, 17, $0F, $60
    .byte 32, $F0, $04, 33, $0F, $20
    .byte 48, $F0, $06, 49, $0F, $60
    .byte 64, $F0, $00, 65, $0F, $00,  $FF
cross_sg_std_masks:
    .byte 16, $C7, $00, 17, $E3, $00
    .byte 32, $C3, $18, 33, $C3, $18
    .byte 48, $C7, $00, 49, $E3, $00,  $FF
cross_sg_dem_masks:
    .byte  0, $8F, $00,  1, $F1, $00
    .byte 16, $8F, $30, 17, $F1, $0C
    .byte 32, $8F, $20, 33, $F1, $04
    .byte 48, $8F, $30, 49, $F1, $0C
    .byte 64, $8F, $00, 65, $F1, $00,  $FF
cross_use_masks:
    .byte 0, $F0, $00,  1, $0F, $00
    .byte 16, $F0, $06, 17, $0F, $60
    .byte 32, $F0, $05, 33, $0F, $A0
    .byte 48, $F0, $06, 49, $0F, $60
    .byte 64, $F0, $00, 65, $0F, $00,  $FF

; Вхід: A = початковий bx, X = ширина у байтах (3 або 6), gy = рядок, cnt = висота
; Вхід: A = індекс у weap_desc (0=SG idle, 1=SG recoil, 2=SG pump, 3=Pistol idle, 4=Pistol recoil)
blit_weap_idx:
    asl
    asl
    asl
    tax
    lda weap_desc,x
    sta ptr
    lda weap_desc+1,x
    sta ptr+1
    lda weap_desc+2,x
    sta ptr3
    lda weap_desc+3,x
    sta ptr3+1
    lda weap_desc+4,x
    sta tmp             ; width
    lda weap_desc+5,x
    sta cnt             ; rows
    lda weap_desc+6,x
    pha                 ; bx
    lda weap_desc+7,x   ; gy
    plx                 ; X = bx
    jsr fb_row_ptr
@row:
    ldy tmp
    dey
@ap:
    lda (ptr2),y
    and (ptr3),y
    ora (ptr),y
    sta (ptr2),y
    dey
    bpl @ap
    clc
    lda ptr
    adc tmp
    sta ptr
    bcc :+
    inc ptr+1
:   clc
    lda ptr3
    adc tmp
    sta ptr3
    bcc :+
    inc ptr3+1
:   clc
    lda ptr2
    adc #16
    sta ptr2
    bcc :+
    inc ptr2+1
:   dec cnt
    bne @row
    rts

; A is the light level (0..16), tmp is the column phase. Preserve X.
load_dith_y0:
    asl
    asl
    ora tmp
    tay
    lda dith_y0,y
    sta z_litBD+0
    lda dith_y1,y
    sta z_litBD+1
    lda dith_y2,y
    sta z_litBD+2
    lda dith_y3,y
    sta z_litBD+3
    rts
load_dith_y4:
    asl
    asl
    ora tmp
    tay
    lda dith_y0,y
    sta z_litBD+4
    lda dith_y1,y
    sta z_litBD+5
    lda dith_y2,y
    sta z_litBD+6
    lda dith_y3,y
    sta z_litBD+7
    rts

load_dith_y8:
    asl
    asl
    ora tmp
    tay
    lda dith_y0,y
    sta z_litBD+8
    lda dith_y1,y
    sta z_litBD+9
    lda dith_y2,y
    sta z_litBD+10
    lda dith_y3,y
    sta z_litBD+11
    rts

add_ptr2_16:
    clc
    lda ptr2
    adc #16
    sta ptr2
    bcc :+
    inc ptr2+1
:   rts

; ORA-блітер без маски для спалахів (A = bx, X = width, ptr = pic, gy, cnt)
blit_ora:
    stx tmp
    tax
    lda gy
    jsr fb_row_ptr
@ora_row:
    ldy tmp
    dey
@ora_ap:
    lda (ptr2),y
    ora (ptr),y
    sta (ptr2),y
    dey
    bpl @ora_ap
    clc
    lda ptr
    adc tmp
    sta ptr
    bcc :+
    inc ptr+1
:   jsr add_ptr2_16
    dec cnt
    bne @ora_row
    rts

; Вхід: A = рядок Y (0..63), X = байт-колонка (0..15). Вихід: ptr2 = FB + Y*16 + X (зберігає Y, tmp, tmp2!)
fb_row_ptr:
    stx ptr2
    tax
    lsr
    lsr
    lsr
    lsr
    clc
    adc #>FB
    sta ptr2+1
    txa
    asl
    asl
    asl
    asl
    ora ptr2
    sta ptr2
    rts

; Тісна позначка брудних рядків 3D-виду: лише [min(cur_top, prev_top) .. max(cur_bot, prev_bot)-1]!
mark_view_dirt:
    lda frame_min_top
    cmp prev_min_top
    bcc :+
    lda prev_min_top
:   tax
    lda frame_min_top
    sta prev_min_top
    lda frame_max_bot
    cmp prev_max_bot
    bcs :+
    lda prev_max_bot
:   sta tmp
    lda frame_max_bot
    sta prev_max_bot
    lda #1
@mkd:
    cpx tmp
    bcs @mkd_dn
    sta ROWDIRT,x
    inx
    bra @mkd
@mkd_dn:
    rts

; ==============================================================================
; Рядок стану у стилі Doom (рядки 56-63):
;   "100% A16 R50  L1 K00/16" або "+25HP"/"SECRET!" + 7-становий портрет!
; ==============================================================================
draw_status:
    lda p_angle
    clc
    adc #32
    rol
    rol
    rol
    and #3
    sta tmp             ; tmp = compass_dir (0=E, 1=S, 2=W, 3=N)

    lda hud_dirty
    bne @redraw
    lda hp
    cmp prev_hp
    bne @redraw
    lda ammo
    cmp prev_ammo
    bne @redraw
    lda armor
    cmp prev_armor
    bne @redraw
    lda kills
    cmp prev_kills
    bne @redraw
    lda level
    cmp prev_lvl
    bne @redraw
    lda msg_id
    cmp prev_msg
    bne @message_changed
    lda weapon_id
    cmp prev_weap
    bne @redraw
    lda tmp
    cmp prev_compass
    bne @compass_changed
    rts
@compass_changed:
    jmp draw_status_compass
@message_changed:
    jmp draw_status_weapon_message

@redraw:
    stz hud_dirty
    lda tmp
    sta prev_compass
    lda weapon_id
    sta prev_weap
    lda hp
    sta prev_hp
    lda ammo
    sta prev_ammo
    lda armor
    sta prev_armor
    lda kills
    sta prev_kills
    lda level
    sta prev_lvl
    lda msg_id
    sta prev_msg

    ldx #56
    lda #1
@mks:
    sta ROWDIRT,x
    inx
    cpx #64
    bne @mks

    lda #<(FB + VIEW_H * 16)
    sta ptr2
    lda #>(FB + VIEW_H * 16)
    sta ptr2+1
    ldy #0
    lda #$FF
@line:
    sta (ptr2),y
    iny
    cpy #16
    bne @line
    lda #0
@clr:
    sta (ptr2),y
    iny
    cpy #128
    bne @clr

    lda #VIEW_H + 2
    sta gy
    ; HP у відсотках: "100%" (півбайти 0..3)
    stz nib
    lda hp
    jsr put_num3
    lda #CH_PCT
    jsr put_char

    ; Патрони: "A16" (півбайти 5..7)
    lda #5
    sta nib
    lda #CH_A
    jsr put_char_inc
    lda ammo
    jsr put_num2_pad

    ; Броня: "R50" (півбайти 9..12)
    lda #9
    sta nib
    lda #CH_R
    jsr put_char_inc
    lda armor
    jsr put_num3_trim

    lda msg_id
    beq @normal_mid
    ; Повідомлення підбору / секрету / зброї (півбайти 14..20)
    ldx msg_id
    dex
    lda msg_str_lo,x
    sta ptr3
    lda msg_str_hi,x
    sta ptr3+1
    lda #14
    sta nib
    jsr draw_font_str
    bra @draw_compass

@normal_mid:
    ; "K00/16 S L1 E" (півбайти 14..26)
    lda #14
    sta nib
    lda #CH_K
    jsr put_char_inc
    lda kills
    jsr put_num2
    lda #CH_SLASH
    jsr put_char_inc
    lda level_mobs
    jsr put_num2
    lda #21
    sta nib
    lda #CH_S
    ldx weapon_id
    beq :+
    lda #CH_P
:   jsr put_char
    lda #23
    sta nib
    lda #CH_L
    jsr put_char_inc
    lda level
    inc a
    jsr put_char

@draw_compass:
    lda #26
    sta nib
    ldx prev_compass
    lda compass_ch,x
    jsr put_char

@draw_face_bar:
    ; 7-становий портрет Doomguy (байти 14-15, рядки 57..63)
    lda hurt_face
    beq @chk_grin
    ldx face_dir
    cpx #3
    bcs @got_face
    ldx #3
    bra @got_face
@chk_grin:
    lda grin_timer
    beq @by_hp
    ldx #6              ; хитра усмішка при підборі / секреті!
    bra @got_face
@by_hp:
    ldx #0
    lda hp
    cmp #60
    bcs @got_face
    inx
    cmp #30
    bcs @got_face
    inx
@got_face:
    txa
    asl
    sta tmp
    asl
    asl
    asl
    sec
    sbc tmp
    tax
    lda #<(FB + (VIEW_H + 1) * 16 + 14)
    sta ptr2
    lda #>(FB + (VIEW_H + 1) * 16 + 14)
    sta ptr2+1
    lda #7
    sta cnt
@frow:
    ldy #0
    lda hud_faces,x
    sta (ptr2),y
    inx
    iny
    lda hud_faces,x
    sta (ptr2),y
    inx
    clc
    lda ptr2
    adc #16
    sta ptr2
    bcc :+
    inc ptr2+1
:   dec cnt
    bne @frow
    rts

; Вивести 0..100 у 3 позиції (з вирівнюванням праворуч: "  6", " 50", "100")
put_num3:
    cmp #100
    bcc @p3_lt100
    pha
    lda #1
    jsr put_char_inc
    pla
    sec
    sbc #100
    jmp put_num2_pad
@p3_lt100:
    pha
    lda #CH_SPC
    jsr put_char_inc
    pla
    cmp #10
    bcs put_num2_pad
    pha
    lda #CH_SPC
    jsr put_char_inc
    pla
    jmp put_char_inc

put_num3_trim:
    cmp #100
    bcc put_num2
    pha
    lda #1
    jsr put_char_inc
    pla
    sec
    sbc #100
    ; fallthrough to put_num2_pad

put_num2_pad:
    sec
    bra put_num2_go
put_num2:
    clc
put_num2_go:
    php                 ; C=1 -> pad leading zero, C=0 -> trim
    ldx #0
@t2:
    cmp #10
    bcc @u2
    sbc #10
    inx
    bra @t2
@u2:
    plp
    pha
    bcs @p2_tens
    cpx #0
    beq @p2_units
@p2_tens:
    txa
    jsr put_char_inc
@p2_units:
    pla
    jmp put_char_inc

; --- Графічні екрани (Титул, Рівні, Перемога, Поразка) у 128x64 GDRAM ---------
clear_fb_all:
    lda #<FB
    sta ptr2
    lda #>FB
    sta ptr2+1
    ldx #4
    lda #0
    ldy #0
@cl:
    sta (ptr2),y
    iny
    bne @cl
    inc ptr2+1
    dex
    bne @cl
    rts

draw_font_str:
    ldy #0
@lp:
    lda (ptr3),y
    cmp #$FF
    beq @dn
    phy
    jsr put_char_inc
    ply
    iny
    bra @lp
@dn:
    rts

draw_logo_banner:
    jsr clear_fb_all
    lda #<logo_pb
    sta ptr
    lda #>logo_pb
    sta ptr+1
    lda #<FB
    sta ptr2
    lda #>FB
    sta ptr2+1
    jmp unpack_packbits_to_ptr2

draw_center_demon_icon:
    stz uu
@col_lp:
    lda uu
    cmp #16
    bcc :+
    eor #$1F
:   tax
    lda spr_col_id,x
    jsr unpack_spr_col
    bcc @nx_col
    lda uu
    lsr
    lsr
    lsr
    clc
    adc #6
    sta bx
    lda uu
    and #7
    tax
    lda bitmask8,x
    sta cbright
    ldy #0
@row_lp:
    lda (spr_ptr),y
    cmp #$FF
    bne @nx_r
    tya
    clc
    adc gy
    ldx bx
    jsr fb_row_ptr
    lda (ptr2)
    ora cbright
    sta (ptr2)
@nx_r:
    iny
    cpy #32
    bne @row_lp
@nx_col:
    inc uu
    lda uu
    cmp #32
    bne @col_lp
    rts

; Розпакування 2-bpp стовпця спрайта A -> SPR_COL_BUF (32B, з кешем prev_spr_col; зберігає tmp/tmp2)
.macro UNPACK_B arr, dst
    .local @z, @w, @dn
    lda arr,x
    beq @z
    cmp #$AA
    beq @w
    sta p1
    and #$0F
    tay
    lda spr_lo0,y
    sta SPR_COL_BUF + dst
    lda spr_lo1,y
    sta SPR_COL_BUF + dst + 1
    lda p1
    lsr
    lsr
    lsr
    lsr
    tay
    lda spr_lo0,y
    sta SPR_COL_BUF + dst + 2
    lda spr_lo1,y
    sta SPR_COL_BUF + dst + 3
    bra @dn
@z: stz SPR_COL_BUF + dst
    stz SPR_COL_BUF + dst + 1
    stz SPR_COL_BUF + dst + 2
    stz SPR_COL_BUF + dst + 3
    bra @dn
@w: lda #$FF
    sta SPR_COL_BUF + dst
    sta SPR_COL_BUF + dst + 1
    sta SPR_COL_BUF + dst + 2
    sta SPR_COL_BUF + dst + 3
@dn:
.endmacro

unpack_spr_col:
    cmp #$FF
    bne :+
    clc
    rts
:   ldy #<SPR_COL_BUF
    sty spr_ptr
    ldy #>SPR_COL_BUF
    sty spr_ptr+1
    cmp prev_spr_col
    bne unpack_spr_col_do
    sec
    rts
unpack_spr_col_do:
    sta prev_spr_col
    tax
    UNPACK_B spr_b0, 0
    UNPACK_B spr_b1, 4
    UNPACK_B spr_b2, 8
    UNPACK_B spr_b3, 12
    UNPACK_B spr_b4, 16
    UNPACK_B spr_b5, 20
    UNPACK_B spr_b6, 24
    UNPACK_B spr_b7, 28
    sec
    rts

show_title_screen:
    jsr draw_logo_banner
    lda #<title_panel_pb
    sta ptr
    lda #>title_panel_pb
    sta ptr+1
    lda #<(FB + 19 * 16)
    sta ptr2
    lda #>(FB + 19 * 16)
    sta ptr2+1
    jsr unpack_packbits_to_ptr2
    lda #19
    sta gy
    jsr draw_center_demon_icon
    ; Рядок складності на рядку 51 ("> MEDIUM <"), "PRESS MIDDLE" на рядку 58
    lda #51
    sta gy
    lda #11
    sta nib
    ldx skill
    lda skill_str_lo,x
    sta ptr3
    lda skill_str_hi,x
    sta ptr3+1
    jsr draw_font_str
    lda #58
    sta gy
    lda #10
    sta nib
    lda #<gstr_press
    sta ptr3
    lda #>gstr_press
    sta ptr3+1
    jsr draw_font_str
    lda #1
    sta force
    jmp lcd_flush

; Вибір складності UP/DOWN на титульному екрані, старт по MIDDLE!
wait_title_skill:
    jsr show_title_screen
    sei
    stz fifo_wr
    stz fifo_rd
    stz mid_chord
    cli
@wt_lp:
    jsr wait_tick
    jsr pop_fifo_btn
    beq @wt_lp
    bit #BTN_MID
    bne @wt_start
    bit #BTN_UP
    beq @wt_dn
    dec skill
    bpl @wt_redr
    lda #2
    sta skill
    bra @wt_redr
@wt_dn:
    bit #BTN_DOWN
    beq @wt_lp
    inc skill
    lda skill
    cmp #3
    bcc @wt_redr
    stz skill
@wt_redr:
    jsr show_title_screen
    bra @wt_lp
@wt_start:
    rts

; Doom Screen Melt (8 кроків стікання колонок у FB!)
screen_melt:
    ldx #15
@sm_init:
    lda melt_init_delay,x
    eor #$FF
    inc a               ; негативна затримка: -delay
    sta MELT_Y,x
    dex
    bpl @sm_init
    lda #8
    sta cnt
@sm_step:
    ldx #15
@sm_col:
    lda MELT_Y,x
    bmi @sm_adv
    ; Зсунути колонку X у FB вниз на 8 рядків (ptr = $0570|X вниз до $0200|X, запис у ptr+128!)
    txa
    ora #$70
    sta ptr
    lda #$05
    sta ptr+1
    ldy #55
@sm_shift:
    phy
    ldy #128
    lda (ptr)
    sta (ptr),y
    ply
    sec
    lda ptr
    sbc #16
    sta ptr
    bcs :+
    dec ptr+1
:   dey
    bpl @sm_shift
    ; Заповнити верхні 8 рядків нулем
    txa
    ora #$70
    sta ptr
    lda #$02
    sta ptr+1
    ldy #7
@sm_clr:
    lda #0
    sta (ptr)
    sec
    lda ptr
    sbc #16
    sta ptr
    dey
    bpl @sm_clr
@sm_adv:
    inc MELT_Y,x
    dex
    bpl @sm_col
    ldx #63
    lda #1
@sm_dirt:
    sta ROWDIRT,x
    dex
    bpl @sm_dirt
    lda cnt
    pha
    jsr lcd_flush
    pla
    sta cnt
    dec cnt
    beq @sm_done
    jmp @sm_step
@sm_done:
    rts

show_level_intro:
    jsr draw_logo_banner
    ldx level
    lda #28
    cpx #0
    bne :+
    lda #20
:   sta gy
    lda lvl_str_x,x
    sta nib
    lda lvl_str_lo,x
    sta ptr3
    lda lvl_str_hi,x
    sta ptr3+1
    jsr draw_font_str

    lda #46
    ldx level
    bne :+
    jsr draw_first_level_controls
    lda #58
:   sta gy
    lda #10
    sta nib
    lda #<gstr_press
    sta ptr3
    lda #>gstr_press
    sta ptr3+1
    jsr draw_font_str
    lda #1
    sta force
    jmp lcd_flush

; Екран міжрівневої статистики: E1M<n> FINISHED, KILLS %, ITEMS %, SECRET %, TIME M:SS
show_intermission:
    jsr clear_fb_all
    lda #4
    sta gy
    lda #8
    sta nib
    lda #CH_E
    jsr put_char_inc
    lda #1
    jsr put_char_inc
    lda #CH_M
    jsr put_char_inc
    lda level
    inc a
    jsr put_char_inc
    inc nib
    lda #<gstr_finished
    sta ptr3
    lda #>gstr_finished
    sta ptr3+1
    jsr draw_font_str

    ; KILLS / ITEMS / SECRET XX%
    lda #16
    sta gy
    lda #<gstr_kills
    sta ptr3
    lda #>gstr_kills
    sta ptr3+1
    lda kills
    ldx level_mobs
    jsr @stat_row

    lda #24
    sta gy
    lda #<gstr_items
    sta ptr3
    lda #>gstr_items
    sta ptr3+1
    lda items_taken
    ldx level_items
    jsr @stat_row

    lda #32
    sta gy
    lda #<gstr_secret
    sta ptr3
    lda #>gstr_secret
    sta ptr3+1
    lda secrets_found
    ldx level_secrets
    jsr @stat_row

    ; TIME M:SS
    lda #42
    sta gy
    lda #6
    sta nib
    lda #<gstr_time
    sta ptr3
    lda #>gstr_time
    sta ptr3+1
    jsr draw_font_str
    lda #14
    sta nib
    lda level_min
    jsr put_num2
    lda #CH_COL
    jsr put_char_inc
    lda level_sec
    jsr put_num2_pad
    jmp show_end_press_common

@stat_row:
    pha
    phx
    lda #6
    sta nib
    jsr draw_font_str
    lda #14
    sta nib
    plx
    pla
    jsr calc_pct
    jsr put_num3_trim
    lda #CH_PCT
    jmp put_char

; A = round(num * 100 / den), або 100 якщо den == 0
calc_pct:
    cpx #0
    bne @cp_ok
    lda #100
    rts
@cp_ok:
    stx int_pct_div
    tay
    beq @cp_zero
    ; 16-бітне округлення: m16 = (den >> 1) + num * 100
    lda int_pct_div
    lsr
    sta m16L
    stz m16H
@cp_mul:
    clc
    lda m16L
    adc #100
    sta m16L
    bcc :+
    inc m16H
:   dey
    bne @cp_mul
    ; Ділення m16H:m16L на int_pct_div (простим відніманням -> результат 0..100)
    ldx #0
@cp_div:
    lda m16H
    bne @cp_sub
    lda m16L
    cmp int_pct_div
    bcc @cp_done
@cp_sub:
    lda m16L
    sec
    sbc int_pct_div
    sta m16L
    bcs :+
    dec m16H
:   inx
    cpx #100
    bcc @cp_div
@cp_done:
    txa
    rts
@cp_zero:
    lda #0
    rts

show_end_screen_died:
    jsr draw_logo_banner
    lda #28
    sta gy
    lda #11
    sta nib
    lda #<gstr_died
    sta ptr3
    lda #>gstr_died
    sta ptr3+1
    jsr draw_font_str
    bra show_end_kills_level

show_end_kills_level:
    lda #40
    sta gy
    lda #11
    sta nib
    lda #CH_K
    jsr put_char_inc
    inc nib
    lda kills
    jsr put_num2
    lda #CH_SLASH
    jsr put_char_inc
    lda level_mobs
    jsr put_num2
    bra show_end_press_common

show_end_screen_victory:
    jsr draw_logo_banner
    lda #28
    sta gy
    lda #11
    sta nib
    lda #<gstr_victory
    sta ptr3
    lda #>gstr_victory
    sta ptr3+1
    jsr draw_font_str
    ; На екрані перемоги показуємо сумарні вбивства за всі 3 рівні!
    lda #40
    sta gy
    lda #12
    sta nib
    lda #CH_K
    jsr put_char_inc
    inc nib
    lda total_kills
    jsr put_num2

show_end_press_common:
    lda #54
    sta gy
    lda #10
    sta nib
    lda #<gstr_press
    sta ptr3
    lda #>gstr_press
    sta ptr3+1
    jsr draw_font_str
    lda #1
    sta force
    jmp lcd_flush

put_char_inc:
    jsr put_char
    inc nib
    rts

put_char:
    sta tmp2
    asl
    asl
    clc
    adc tmp2
    tax
    lda #5
    sta cnt
    jsr nib_ptr
@r:
    lda font,x
    jsr put_nib
    inx
    tya
    clc
    adc #16
    tay
    dec cnt
    bne @r
    rts

; ==============================================================================
; Повноекранний Automap 128x64 (2x2 пікселі на клітинку 64x32, туман війни SEEN):
;   - MID+DOWN відкриває / закриває карту;
;   - Стрілки та стрейф працюють наживо у follow-mode (~15-25 мс на крок)!
; ==============================================================================
enter_automap:
    jsr clear_fb_all
    stz ty
@am_y:
    stz tx
@am_x:
    jsr automap_draw_cell
    inc tx
    lda tx
    cmp #64
    bne @am_x
    inc ty
    lda ty
    cmp #32
    bne @am_y
    lda #1
    sta map_blink_prev
    lda #$FF
    sta map_nose_x
    sta map_nose_y
    jsr automap_draw_picks
    jsr automap_draw_mobs
    jsr automap_draw_player
    lda posX_hi
    sta map_prev_x
    lda posY_hi
    sta map_prev_y
    lda #1
    sta force
    jmp lcd_flush

automap_update_player:
    ; Стерти попередню клітинку гравця та старий вказівник напрямку
    lda map_nose_x
    cmp #$FF
    beq :+
    sta tx
    lda map_nose_y
    sta ty
    jsr automap_draw_cell
    lda map_nose_y
    jsr automap_dirty_cell_y
:   lda map_prev_x
    sta tx
    lda map_prev_y
    sta ty
    jsr automap_draw_cell
    lda map_prev_y
    jsr automap_dirty_cell_y

    ldx #$FF
@au_y:
    ldy #$FF
@au_x:
    txa
    clc
    adc posY_hi
    cmp #32
    bcs @au_nx
    sta ty
    tya
    clc
    adc posX_hi
    cmp #64
    bcs @au_nx
    sta tx
    jsr automap_draw_cell
    lda ty
    jsr automap_dirty_cell_y
@au_nx:
    iny
    cpy #2
    bne @au_x
    inx
    cpx #2
    bne @au_y

    lda #1
    sta map_blink_prev
    jsr automap_draw_picks
    jsr automap_draw_mobs
    jsr automap_draw_player
    lda posY_hi
    jsr automap_dirty_cell_y
    lda map_nose_y
    cmp #$FF
    beq :+
    jsr automap_dirty_cell_y
:   lda posX_hi
    sta map_prev_x
    lda posY_hi
    sta map_prev_y
    jmp lcd_flush

exit_automap:
    lda #1
    sta force
    sta hud_dirty
    stz half_res
    stz need_settle
    stz cache_valid
    stz even_cache_valid
    stz even_valid
    jsr reset_prev_stop
    jmp update_view

automap_dirty_cell_y:
    phx
    asl
    tax
    lda #1
    sta ROWDIRT,x
    sta ROWDIRT+1,x
    plx
    rts

; Перевірити чи клітинка (tx, ty) відкрита у SEEN (Z=0 -> SEEN, Z=1 -> не бачена)
is_cell_seen:
    ldy ty
    lda tx
    lsr
    lsr
    lsr
    ora seen_row_lo,y
    tay
    lda SEEN,y
    pha
    lda tx
    and #7
    tay
    pla
    and bitmask8,y
    rts

; Намалювати клітинку (tx, ty) 2x2 у FB, якщо вона у масці SEEN
automap_draw_cell:
    phx
    phy
    jsr is_cell_seen
    beq @am_blank

    jsr get_tile        ; A = 0..7
    beq @am_blank
    cmp #T_DOOR
    beq @am_door
    cmp #T_EXIT
    beq @am_exit
    ; Стіни (1..4, 7=секрет) -> суцільний квадрат 2x2 (11 / 11)
    lda #3
    sta tmp
    sta tmp2
    bra @am_plot
@am_door:
    lda #3              ; 11 / 00
    sta tmp
    stz tmp2
    bra @am_plot
@am_exit:
    lda #2              ; 10 / 01 (шахівниця)
    sta tmp
    lda #1
    sta tmp2
    bra @am_plot
@am_blank:
    stz tmp
    stz tmp2
@am_plot:
    jsr automap_put_2x2
    ply
    plx
    rts

; Статичні 1px-точки предметів на Automap (лише у бачених клітинках SEEN)
automap_draw_picks:
    ldx #0
@adp_lp:
    cpx pick_count
    bcs @adp_dn
    lda PICKX,x
    cmp #$FF
    beq @adp_nx
    sta tx
    lda PICKY,x
    sta ty
    cmp posY_hi
    bne @adp_vis
    lda tx
    cmp posX_hi
    beq @adp_nx
@adp_vis:
    jsr is_cell_seen
    beq @adp_nx
    phx
    lda #2              ; 1px верхній-лівий кут клітинки
    sta tmp
    stz tmp2
    jsr automap_put_2x2
    lda ty
    jsr automap_dirty_cell_y
    plx
@adp_nx:
    inx
    bra @adp_lp
@adp_dn:
    rts

; Живі вороги на Automap: map_blink_prev != 0 -> 1px точка; == 0 -> відновити клітинку карти
automap_draw_mobs:
    ldx #0
@adm_lp:
    cpx mob_count
    bcs @adm_dn
    lda MOBX,x
    cmp #$FF
    beq @adm_nx
    lda MOBST,x
    cmp #2
    beq @adm_nx         ; трупи на Automap не показуємо!
    lda MOBX,x
    sta tx
    lda MOBY,x
    sta ty
    cmp posY_hi
    bne @adm_chk
    lda tx
    cmp posX_hi
    beq @adm_nx
@adm_chk:
    lda MOBALERT,x
    bne @adm_show
    jsr is_cell_seen
    beq @adm_nx
@adm_show:
    phx
    lda map_blink_prev
    beq @adm_erase
    lda #1              ; 1px верхній-правий кут клітинки
    sta tmp
    stz tmp2
    jsr automap_put_2x2
    bra @adm_dirt
@adm_erase:
    jsr automap_draw_cell
@adm_dirt:
    lda ty
    jsr automap_dirty_cell_y
    plx
@adm_nx:
    inx
    bra @adm_lp
@adm_dn:
    rts

automap_draw_player:
    phx
    phy
    lda map_blink_prev
    beq @am_blink_off
    lda posX_hi
    sta tx
    lda posY_hi
    sta ty
    lda #3
    sta tmp
    sta tmp2
    jsr automap_put_2x2
    ; Намалювати контрастний XOR-вказівник напрямку у сусідній клітинці!
    lda p_angle
    clc
    adc #16
    lsr
    lsr
    lsr
    lsr
    lsr
    and #7
    tax                 ; X = octant 0..7
    lda posX_hi
    clc
    adc oct_dx,x
    cmp #64
    bcs @no_nose
    sta tx
    lda posY_hi
    clc
    adc oct_dy,x
    cmp #32
    bcs @no_nose
    sta ty
    lda tx
    sta map_nose_x
    lda ty
    sta map_nose_y
    lda oct_top2,x
    sta tmp
    lda oct_bot2,x
    sta tmp2
    jsr automap_xor_2x2
    ply
    plx
    rts
@no_nose:
    lda #$FF
    sta map_nose_x
    sta map_nose_y
    ply
    plx
    rts
@am_blink_off:
    lda posX_hi
    sta tx
    lda posY_hi
    sta ty
    jsr automap_draw_cell
    lda map_nose_x
    cmp #$FF
    beq :+
    sta tx
    lda map_nose_y
    sta ty
    jsr automap_draw_cell
:   ply
    plx
    rts

automap_xor_2x2:
    lda ty
    asl
    jsr fb_row_tx_2x2
    lda cnt
    ora tmp
    tax
    lda expand,x
    ldy #0
    eor (ptr2),y
    sta (ptr2),y
    lda cnt
    ora tmp2
    tax
    lda expand,x
    ldy #16
    eor (ptr2),y
    sta (ptr2),y
    rts

fb_row_tx_2x2:
    sta gy
    lda tx
    lsr
    lsr
    tax
    lda gy
    jsr fb_row_ptr
    lda tx
    and #3
    asl
    asl
    sta cnt
    rts

; Записати 2x2 пікселі (tmp = верхній 2-біт, tmp2 = нижній 2-біт) у клітинці (tx, ty)
automap_put_2x2:
    lda ty
    asl
    jsr fb_row_tx_2x2
    lda cnt             ; база таблиці expand[k*4]
    ora #3
    tax
    lda expand,x
    eor #$FF
    sta cmask           ; інверсна маска 2-бітної позиції
    lda cnt
    ora tmp
    tax
    lda expand,x
    sta cbright
    ldy #0
    lda (ptr2),y
    and cmask
    ora cbright
    sta (ptr2),y
    lda cnt
    ora tmp2
    tax
    lda expand,x
    sta cbright
    ldy #16
    lda (ptr2),y
    and cmask
    ora cbright
    sta (ptr2),y
    rts

nib_ptr:
    lda gy
    lsr
    lsr
    lsr
    lsr
    clc
    adc #>FB
    sta ptr+1
    lda gy
    asl
    asl
    asl
    asl
    sta ptr
    lda nib
    lsr
    ora ptr
    sta ptr
    ldy #0
    rts

put_nib:
    and #$0F
    sta tmp
    lda nib
    and #1
    bne @low
    lda tmp
    asl
    asl
    asl
    asl
    sta tmp
    lda (ptr),y
    and #$0F
    ora tmp
    sta (ptr),y
    rts
@low:
    lda (ptr),y
    and #$F0
    ora tmp
    sta (ptr),y
    rts

; ==============================================================================
; Передача кадру на ST7920 (злиття 1-слівних пропусків + чистий abort між рядками)
; ==============================================================================
.align 64
send_cmd_pipe:
    stz DDRB
    sta PORTB           ; попередній запис PORTB поки DDRB=0 (шини Hi-Z!)
    ldx #LCD_RW
    stx PORTA
    lda #(LCD_RW | LCD_E)
@busy:
    sta PORTA
    bit PORTB
    stx PORTA
    bmi @busy
    stz PORTA           ; RW=0, E=0 до ввімкнення виходу DDRB=$FF
    dec DDRB
    lda #LCD_E
    sta PORTA
    stz PORTA
    rts

send_byte_ptr2:
    lda (ptr2),y
    sta (ptr),y
    iny
send_dat_pipe:
    stz DDRB
    sta PORTB           ; попередній запис PORTB поки DDRB=0
    ldx #LCD_RW
    stx PORTA
    lda #(LCD_RW | LCD_E)
@busy:
    sta PORTA
    bit PORTB
    stx PORTA
    bmi @busy
    lda #LCD_RS
    sta PORTA           ; RW=0, E=0 до DDRB=$FF
    dec DDRB
    ldx #(LCD_RS | LCD_E)
    stx PORTA
    sta PORTA
    rts

; Єдиний обробник брудних рядків ST7920 (A = сторінка 0..3, Y = зсув брудного слова 0,2..14)
flush_page_dirty:
    clc
    adc #>FB
    sta ptr2+1
    clc
    adc #(>SHADOW - >FB)
    sta ptr+1
    lda lcd_rofs
    sta ptr2
    sta ptr
@fp_dirty:
    tya
    lsr
    ora tmp2
    sta tmp
    lda yy
    ora #$80
    jsr send_cmd_pipe   ; SetY (зберігає Y!)
    lda (ptr2),y
    sta (ptr),y
    sta lcd_b0
    iny
    lda (ptr2),y
    sta (ptr),y
    sta lcd_byte
    iny
    lda tmp
    ora #$80
    jsr send_cmd_pipe   ; SetX (зберігає Y!)
    stz lcd_nxt
    cpy #16
    beq @fp_sx_dn
    lda (ptr2),y
    cmp (ptr),y
    bne @fp_sx_1
    iny
    lda (ptr2),y
    cmp (ptr),y
    bne @fp_sx_1d
    dey
    lda #2
    bra @fp_sx_set
@fp_sx_1d:
    dey
@fp_sx_1:
    lda #1
@fp_sx_set:
    sta lcd_nxt
@fp_sx_dn:
    lda lcd_b0
    jsr send_dat_pipe
    bra @fp_b1_send
@fp_send_word:
    lda (ptr2),y
    sta (ptr),y
    iny
    jsr send_dat_pipe
    lda (ptr2),y
    sta (ptr),y
    sta lcd_byte
    iny
    stz lcd_nxt
    cpy #16
    beq @fp_b1_send
    lda (ptr2),y
    cmp (ptr),y
    bne @fp_sw_la1
    iny
    lda (ptr2),y
    cmp (ptr),y
    bne @fp_sw_la1_dey
    dey
    lda #2
    bra @fp_sw_set
@fp_sw_la1_dey:
    dey
@fp_sw_la1:
    lda #1
@fp_sw_set:
    sta lcd_nxt
@fp_b1_send:
    lda lcd_byte
    jsr send_dat_pipe
    lda lcd_nxt
    beq @fp_done
    cmp #1
    beq @fp_send_word
    iny
    iny
    cpy #16
    beq @fp_done
    lda (ptr2),y
    cmp (ptr),y
    bne @fp_coal
    iny
    lda (ptr2),y
    cmp (ptr),y
    bne @fp_coal_odd
    iny
    cpy #16
    bne @fp_rescan
@fp_done:
    rts
@fp_coal_odd:
    dey
@fp_coal:
    dey
    dey
    bra @fp_send_word
@fp_rescan:
    lda (ptr2),y
    cmp (ptr),y
    bne @fp_rescan_hit
    iny
    lda (ptr2),y
    cmp (ptr),y
    bne @fp_rescan_odd
    iny
    cpy #16
    bne @fp_rescan
    rts
@fp_rescan_odd:
    dey
@fp_rescan_hit:
    jmp @fp_dirty

.macro SCAN_PAGE fb_base, sh_base, pg
    .local h0, h1, h2, h3, h4, h5, h6, h7, go
    ldx lcd_rofs
    lda fb_base + 0, x
    cmp sh_base + 0, x
    bne h0
    lda fb_base + 1, x
    cmp sh_base + 1, x
    bne h0
    lda fb_base + 2, x
    cmp sh_base + 2, x
    bne h1
    lda fb_base + 3, x
    cmp sh_base + 3, x
    bne h1
    lda fb_base + 4, x
    cmp sh_base + 4, x
    bne h2
    lda fb_base + 5, x
    cmp sh_base + 5, x
    bne h2
    lda fb_base + 6, x
    cmp sh_base + 6, x
    bne h3
    lda fb_base + 7, x
    cmp sh_base + 7, x
    bne h3
    lda fb_base + 8, x
    cmp sh_base + 8, x
    bne h4
    lda fb_base + 9, x
    cmp sh_base + 9, x
    bne h4
    lda fb_base + 10, x
    cmp sh_base + 10, x
    bne h5
    lda fb_base + 11, x
    cmp sh_base + 11, x
    bne h5
    lda fb_base + 12, x
    cmp sh_base + 12, x
    bne h6
    lda fb_base + 13, x
    cmp sh_base + 13, x
    bne h6
    lda fb_base + 14, x
    cmp sh_base + 14, x
    bne h7
    lda fb_base + 15, x
    cmp sh_base + 15, x
    bne h7
    rts
h0: ldy #0
    bra go
h1: ldy #2
    bra go
h2: ldy #4
    bra go
h3: ldy #6
    bra go
h4: ldy #8
    bra go
h5: ldy #10
    bra go
h6: ldy #12
    bra go
h7: ldy #14
go: lda #pg
    jmp flush_page_dirty
.endmacro

scan_p2: SCAN_PAGE $0200, $1000, 0
scan_p3: SCAN_PAGE $0300, $1100, 1
scan_p4: SCAN_PAGE $0400, $1200, 2
scan_p5: SCAN_PAGE $0500, $1300, 3

lcd_flush_hud:
    lda #$08
    sta tmp2
    lda #$80
    sta lcd_rofs
    lda #24
    sta yy
@hrow:
    ldx yy
    stz ROWDIRT+32,x
    jsr scan_p5
    lda lcd_rofs
    clc
    adc #16
    sta lcd_rofs
    inc yy
    lda yy
    cmp #32
    bne @hrow
    rts

lcd_flush:
    lda force
    beq @diff_mode
    stz force
    ldx #63
@clrd:
    stz ROWDIRT,x
    dex
    bpl @clrd
    lda #<FB
    sta ptr2
    lda #>FB
    sta ptr2+1
    lda #<SHADOW
    sta ptr
    lda #>SHADOW
    sta ptr+1
    stz yy

@full_row:
    lda yy
    ora #$80
    jsr send_cmd_pipe
    lda #$80
    jsr send_cmd_pipe
    ldy #0
@full_top:
    jsr send_byte_ptr2
    cpy #16
    bne @full_top
    inc ptr2+1
    inc ptr2+1
    inc ptr+1
    inc ptr+1
    ldy #0
@full_bot:
    jsr send_byte_ptr2
    cpy #16
    bne @full_bot
    dec ptr2+1
    dec ptr2+1
    dec ptr+1
    dec ptr+1
    jsr @adv_row
    lda yy
    cmp #32
    bne @full_row
    rts

@diff_mode:
    stz yy
    stz lcd_rofs
@drow_lp:
    lda abort_en
    beq @row_ready
    lda fifo_wr
    cmp fifo_rd
    bne @row_abort
    lda irq_btn_prev
    beq @row_ready
@row_abort:
    lda #1
    sta aborted
    sec
    rts
@row_ready:
    ldx yy
    lda ROWDIRT,x
    beq @do_bot
    stz ROWDIRT,x
    stz tmp2
    cpx #16
    bcs @top_hi
    jsr scan_p2
    bra @do_bot
@top_hi:
    jsr scan_p3
@do_bot:
    ldx yy
    lda ROWDIRT+32,x
    beq @next_drow
    stz ROWDIRT+32,x
    lda #$08
    sta tmp2
    cpx #16
    bcs @bot_hi
    jsr scan_p4
    bra @next_drow
@bot_hi:
    jsr scan_p5
@next_drow:
    lda lcd_rofs
    clc
    adc #16
    sta lcd_rofs
    inc yy
    lda yy
    cmp #32
    bne @drow_lp
    rts

@adv_row:
    clc
    lda ptr2
    adc #16
    sta ptr2
    sta ptr
    bcc :+
    inc ptr2+1
    inc ptr+1
:   inc yy
    rts

; --- Очікування MIDDLE (миттєво по натисканню!) та переривання T1 ----------
wait_mid:
@rel0:
    lda irq_btn_prev
    beq @rel0_done
    jsr wait_tick
    bra @rel0
@rel0_done:
    sei
    stz fifo_wr
    stz fifo_rd
    stz mid_chord
    cli
@w:
    jsr wait_tick
    lda irq_btn_prev
    and #BTN_MID
    beq @w
    sei
    stz fifo_wr
    stz fifo_rd
    stz mid_chord
    cli
    rts

wait_tick:
    wai
    lda tick
    beq wait_tick
    stz tick
    rts

pause:
    sta cnt
@w:
    jsr wait_tick
    dec cnt
    bne @w
    rts

; The pose has already reached the LCD. Two wakeups give it a full tick.
; Peek at the oldest request without consuming it or changing chord order.
; A buffered shot keeps its usual weapon cadence.
pause_combat:
    sta cnt
    jsr wait_tick
    dec cnt
    beq @done
@wait:
    jsr wait_tick
    dec cnt
    beq @done
    ldx fifo_rd
    cpx fifo_wr
    beq @held
    lda btn_fifo,x
    cmp #BTN_MID
    beq @wait
    rts
@held:
    lda irq_btn_prev
    bit #BTN_MID
    beq @arrows
    and #(BTN_LEFT | BTN_RIGHT)
    bra @held_motion
@arrows:
    and #(BTN_UP | BTN_DOWN | BTN_LEFT | BTN_RIGHT)
@held_motion:
    beq @wait
@done:
    rts

irq:
    pha
    phx
    phy
    bit T1CL
    inc tick
    inc uptime_ticks

    lda msg_timer
    beq :+
    dec msg_timer
:   lda grin_timer
    beq :+
    dec grin_timer
:   ldx #3
@irq_ad:
    lda ADOOR_X,x
    cmp #$FF
    beq :+
    lda ADOOR_T,x
    beq :+
    dec ADOOR_T,x
:   dex
    bpl @irq_ad
    lda fb_active
    beq :+
    inc fb_tick
:   lda mob_glide_on
    beq :+
    inc mob_glide_tick
:   ; Секундний таймер рівня (50 тіків = 1 секунда при 1 МГц)
    inc sec_sub
    lda sec_sub
    cmp #50
    bcc @btn_scan
    stz sec_sub
    inc level_sec
    lda level_sec
    cmp #60
    bcc @btn_scan
    stz level_sec
    inc level_min

@btn_scan:
    lda PORTA
    eor #$FF
    and #$1F
    sta irq_cur
    eor irq_btn_prev
    and irq_cur
    sta irq_rise

    lda irq_cur
    bit #BTN_MID
    beq @mid_up

    ; MID натиснута (режим shift!)
    lda irq_rise
    bit #BTN_MID
    beq :+
    stz mid_chord
:   lda irq_rise
    bit #(BTN_UP | BTN_DOWN | BTN_LEFT | BTN_RIGHT)
    beq @save_prev
    lda #1
    sta mid_chord
    lda irq_rise
    bit #BTN_UP
    beq :+
    lda #ACT_WEAP
    bra @push_fifo
:   bit #BTN_DOWN
    beq :+
    lda #ACT_MAP
    bra @push_fifo
:   bit #BTN_LEFT
    beq :+
    lda #ACT_STRAFE_L
    bra @push_fifo
:   bit #BTN_RIGHT
    beq @save_prev
    lda #ACT_STRAFE_R
    bra @push_fifo

@mid_up:
    ; MID відпущена: якщо була натиснута і не було акорду -> постріл / дія!
    lda irq_btn_prev
    bit #BTN_MID
    beq @chk_arrows_rise
    lda mid_chord
    bne @chk_arrows_rise
    lda #BTN_MID
    jsr push_fifo_a
@chk_arrows_rise:
    lda irq_rise
    and #$1E
    beq @save_prev
    lda irq_cur
    and #$1E            ; кладемо всі одночасно натиснуті стрілки (рух + поворот!)
@push_fifo:
    jsr push_fifo_a
@save_prev:
    lda irq_cur
    sta irq_btn_prev

@mob_t:
    lda mob_active
    beq @done
    dec mob_timer
    bne @done
    lda mob_pending
    cmp #$FF
    beq :+
    inc mob_pending
:   ldx skill
    lda skill_mob_int,x
    sta mob_timer
@done:
    ply
    plx
    pla
nmi:
    rti

push_fifo_a:
    tay
    ldx fifo_wr
    txa
    inc a
    and #7
    cmp fifo_rd
    beq @pf_full
    pha
    tya
    sta btn_fifo,x
    pla
    sta fifo_wr
@pf_full:
    rts

; --- Дані в ROM ---------------------------------------------------------------
.segment "RODATA"
.include "doom_data.inc"
.segment "RODATA"

reveal_masks: .byte $C0, $E0, $70, $38, $1C, $0E, $07, $03
bitmask8: .byte $80, $40, $20, $10, $08, $04, $02, $01

msg_med_txt:     .byte CH_PLUS, 2, 5, CH_H, CH_P, $FF
msg_ammo_txt:    .byte CH_PLUS, 8, CH_A, CH_M, $FF
msg_armor_txt:   .byte CH_PLUS, 5, 0, CH_A, CH_R, $FF
msg_secret_txt:  .byte CH_S, CH_E, CH_C, CH_R, CH_E, CH_T, CH_BANG, $FF
msg_shotgun_txt: .byte CH_S, CH_H, CH_O, CH_T, CH_G, CH_U, CH_N, $FF
msg_pistol_txt:  .byte CH_P, CH_I, CH_S, CH_T, CH_O, CH_L, $FF
msg_str_lo: .byte <msg_med_txt, <msg_ammo_txt, <msg_armor_txt, <msg_secret_txt, <msg_shotgun_txt, <msg_pistol_txt
msg_str_hi: .byte >msg_med_txt, >msg_ammo_txt, >msg_armor_txt, >msg_secret_txt, >msg_shotgun_txt, >msg_pistol_txt
compass_ch: .byte CH_E, CH_S, CH_W, CH_N

gstr_press:    .byte CH_P, CH_R, CH_E, CH_S, CH_S, CH_SPC, CH_M, CH_I, CH_D, CH_D, CH_L, CH_E, $FF
gstr_died:     .byte CH_Y, CH_O, CH_U, CH_SPC, CH_D, CH_I, CH_E, CH_D, CH_BANG, $FF
gstr_victory:  .byte CH_V, CH_I, CH_C, CH_T, CH_O, CH_R, CH_Y, CH_BANG, $FF
gstr_finished: .byte CH_F, CH_I, CH_N, CH_I, CH_S, CH_H, CH_E, CH_D, $FF
gstr_kills:    .byte CH_K, CH_I, CH_L, CH_L, CH_S, $FF
gstr_items:    .byte CH_I, CH_T, CH_E, CH_M, CH_S, $FF
gstr_secret:   .byte CH_S, CH_E, CH_C, CH_R, CH_E, CH_T, $FF
gstr_time:     .byte CH_T, CH_I, CH_M, CH_E, $FF

gstr_sk_easy:  .byte CH_GT, CH_SPC, CH_E, CH_A, CH_S, CH_Y, CH_SPC, CH_LT, $FF
gstr_sk_med:   .byte CH_GT, CH_SPC, CH_M, CH_E, CH_D, CH_I, CH_U, CH_M, CH_SPC, CH_LT, $FF
gstr_sk_hard:  .byte CH_GT, CH_SPC, CH_H, CH_A, CH_R, CH_D, CH_SPC, CH_LT, $FF
skill_str_lo:  .byte <gstr_sk_easy, <gstr_sk_med, <gstr_sk_hard
skill_str_hi:  .byte >gstr_sk_easy, >gstr_sk_med, >gstr_sk_hard

oct_dx:   .byte 1, 1, 0, $FF, $FF, $FF, 0, 1
oct_dy:   .byte 0, 1, 1, 1, 0, $FF, $FF, $FF
oct_top2: .byte 2, 2, 3, 1, 1, 0, 0, 0
oct_bot2: .byte 0, 0, 0, 0, 0, 1, 3, 2
kb_o:     .byte 0, 3, 6, 3
spr_lo0:  .byte $00,$01,$FF,$FF, $00,$01,$FF,$FF, $00,$01,$FF,$FF, $00,$01,$FF,$FF
spr_lo1:  .byte $00,$00,$00,$00, $01,$01,$01,$01, $FF,$FF,$FF,$FF, $FF,$FF,$FF,$FF

; Таблиця дескрипторів зброї (5 x 8B): pic_lo, pic_hi, imk_lo, imk_hi, w, rows, bx, gy
weap_desc:
    .byte <gun_pic,      >gun_pic,      <gun_imask,      >gun_imask,      6, gun_ROWS,      5, VIEW_H - gun_ROWS
    .byte <gun_pic,      >gun_pic,      <gun_imask,      >gun_imask,      6, gun_ROWS - 5,  5, VIEW_H - gun_ROWS + 5
    .byte <gun_pump_pic, >gun_pump_pic, <gun_pump_imask, >gun_pump_imask, 6, gun_pump_ROWS, 5, VIEW_H - gun_pump_ROWS
    .byte <pistol_pic,   >pistol_pic,   <pistol_imask,   >pistol_imask,   4, pistol_ROWS,   6, VIEW_H - pistol_ROWS
    .byte <pistol_pic,   >pistol_pic,   <pistol_imask,   >pistol_imask,   4, pistol_ROWS-3, 6, VIEW_H - pistol_ROWS + 3

mob_spr_map:   .byte 0, 4, 5           ; 0=Pinky(0), 1=Zombie(4), 2=Imp(5)
mob_init_hp:   .byte 3, 1, 2           ; Pinky=3HP, Zombie=1HP, Imp=2HP
skill_bit:     .byte 1, 2, 4           ; WAD thing skill flags: bit0=Easy, bit1=Med, bit2=Hard
skill_mob_int: .byte 125, 100, 75      ; 2.5s / 2.0s / 1.5s інтервал ворогів
glide_dhi:     .byte $FF, $00, $00, $00, $00, $01, $01
glide_lo:      .byte $C0, $00, $40, $80, $C0, $00, $40

EMIT_TEXTURE_CARRIES

.segment "CODE"
; All other HUD fields match their snapshots. Keep the existing row flags
; so a pending HUD transfer has the same coverage as a full redraw.
draw_status_compass:
    ; IRQ can expire a grin before the foreground clears face_dir.
    lda face_dir
    cmp #6
    beq @redraw
    lda hurt_face
    ora grin_timer
    bne @redraw
    lda tmp
    sta prev_compass
    tax
    lda #VIEW_H + 2
    sta gy
    lda #26
    sta nib
    jsr mark_status_rows
    lda compass_ch,x
    jmp put_char
@redraw:
    jmp force_status_redraw

; The weapon message owns the whole middle field. Reuse the other fields
; only when their snapshots match and the portrait has no timed state.
draw_status_weapon_message:
    lda tmp
    cmp prev_compass
    bne force_status_redraw
    lda face_dir
    cmp #6
    beq force_status_redraw
    lda hurt_face
    ora grin_timer
    bne force_status_redraw
    ldx weapon_id
    cpx prev_weap
    beq force_status_redraw
    lda msg_id
    sec
    sbc #MSG_SHOTGUN
    cmp #2
    bcs force_status_redraw
    sta tmp2
    cpx tmp2
    bne force_status_redraw
    stx prev_weap
    ldx msg_id
    stx prev_msg
    dex
    lda msg_str_lo,x
    sta ptr3
    lda msg_str_hi,x
    sta ptr3+1
    ldx #5
@clear:
.repeat 5, row
    stz FB + (VIEW_H + 2 + row) * 16 + 7,x
.endrepeat
    dex
    bpl @clear
    lda #14
    sta nib
    lda #VIEW_H + 2
    sta gy
    jsr mark_status_rows
    jmp draw_font_str

force_status_redraw:
    lda #1
    sta hud_dirty
    jmp draw_status

mark_status_rows:
    ldy #7
    lda #1
@mark:
    sta ROWDIRT + VIEW_H,y
    dey
    bpl @mark
    rts

; Pose 1 never overwrites WALL_FB or its bounds. Keep the ambient snapshot
; across the flash only when the full projection still describes this view.
render_muzzle:
    lda wall_fb_valid
    beq @cold
    lda cache_valid
    beq @cold
    lda p_angle
    cmp cache_ang
    bne @cold
    lda abort_en
    ora exit_flipped
    ora door_anim_step
    ora grin_timer
    bne @cold

    jsr update_view

    ; Awake actors can bob between ticks. Also keep the full pump path
    ; when finalizing pain could expose one of them in the next projection.
    ldy vis_cnt
    cpy #MAX_VIS
    bcs @done
@visible:
    dey
    bmi @pain
    lda VIS_TYPE,y
    bmi @done
    bra @visible
@pain:
    ldx mob_count
@next_mob:
    dex
    bmi @keep
    lda MOBST,x
    cmp #1
    bne @next_mob
    lda MOBHP,x
    bne @done
    bra @next_mob
@keep:
    lda #1
    sta wall_fb_valid
@done:
    rts
@cold:
    jmp update_view

; Draw the physical button guide on the first map's existing intro.
draw_first_level_controls:
    ldx #0
@line:
    lda first_controls,x
    sta gy
    lda first_controls+1,x
    sta nib
    lda first_controls+2,x
    sta ptr3
    lda first_controls+3,x
    sta ptr3+1
    phx
    jsr draw_font_str
    plx
    inx
    inx
    inx
    inx
    cpx #(first_controls_end - first_controls)
    bne @line
    rts

first_controls:
    .byte 28, 4, <first_move, >first_move
    .byte 35, 5, <first_action, >first_action
    .byte 42, 2, <first_chords, >first_chords
    .byte 49, 5, <first_strafe, >first_strafe
first_controls_end:
first_move:  ; UP/DOWN MOVE   L/R TURN
    .byte CH_U, CH_P, CH_SLASH, CH_D, CH_O, CH_W, CH_N, CH_SPC, CH_M, CH_O, CH_V, CH_E
    .byte CH_SPC, CH_SPC, CH_SPC, CH_L, CH_SLASH, CH_R, CH_SPC, CH_T, CH_U, CH_R, CH_N, $FF
first_action:  ; TAP MIDDLE TO FIRE/USE
    .byte CH_T, CH_A, CH_P, CH_SPC, CH_M, CH_I, CH_D, CH_D, CH_L, CH_E, CH_SPC, CH_T, CH_O
    .byte CH_SPC, CH_F, CH_I, CH_R, CH_E, CH_SLASH, CH_U, CH_S, CH_E, $FF
first_chords:  ; MID+UP WEAPON   MID+DOWN MAP
    .byte CH_M, CH_I, CH_D, CH_PLUS, CH_U, CH_P, CH_SPC, CH_W, CH_E, CH_A, CH_P, CH_O, CH_N
    .byte CH_SPC, CH_SPC, CH_SPC, CH_M, CH_I, CH_D, CH_PLUS, CH_D, CH_O, CH_W, CH_N, CH_SPC, CH_M, CH_A, CH_P, $FF
first_strafe:  ; MID+LEFT/RIGHT STRAFE
    .byte CH_M, CH_I, CH_D, CH_PLUS, CH_L, CH_E, CH_F, CH_T, CH_SLASH, CH_R, CH_I, CH_G, CH_H
    .byte CH_T, CH_SPC, CH_S, CH_T, CH_R, CH_A, CH_F, CH_E, $FF

EMIT_COMPILED_WALL_SPANS

.segment "VECTORS"
    .word nmi, reset, irq
