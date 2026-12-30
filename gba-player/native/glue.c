/* Ponte mínima entre o núcleo mGBA e o JavaScript. */
#include <mgba/core/core.h>
#include <mgba/core/log.h>
#include <mgba/core/blip_buf.h>
#include <mgba-util/vfs.h>
#include <emscripten.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define WIDTH 240
#define HEIGHT 160
#define AUDIO_FRAMES 4096

static struct mCore* core;
static uint32_t video[WIDTH * HEIGHT];
static int16_t audio[AUDIO_FRAMES * 2];
static void* romCopy;
static void* saveClone;

static void quietLog(struct mLogger* l, int category, enum mLogLevel level, const char* format, va_list args) {
	(void) l; (void) category; (void) level; (void) format; (void) args;
}
static struct mLogger logger = { .log = quietLog };

EMSCRIPTEN_KEEPALIVE int gba_load(const uint8_t* rom, size_t size, int sampleRate, const uint8_t* save, size_t saveSize) {
	mLogSetDefaultLogger(&logger);
	if (core) {
		return 0; /* uma ROM por página; trocar de ROM recarrega a página */
	}
	romCopy = malloc(size);
	if (!romCopy) return 0;
	memcpy(romCopy, rom, size);
	struct VFile* vf = VFileFromConstMemory(romCopy, size);
	core = mCoreFindVF(vf);
	if (!core) return 0;
	if (!core->init(core)) return 0;
	mCoreInitConfig(core, NULL);
	core->setVideoBuffer(core, (color_t*) video, WIDTH);
	core->setAudioBufferSize(core, 2048);
	if (!core->loadROM(core, vf)) return 0;
	/* save em memória; um bloco vazio vira Flash apagada no primeiro acesso */
	struct VFile* sav = saveSize ? VFileMemChunk(save, saveSize) : VFileMemChunk(NULL, 0);
	if (!sav || !core->loadSave(core, sav)) return 0;
	core->reset(core);
	blip_set_rates(core->getAudioChannel(core, 0), core->frequency(core), sampleRate);
	blip_set_rates(core->getAudioChannel(core, 1), core->frequency(core), sampleRate);
	return 1;
}

EMSCRIPTEN_KEEPALIVE void gba_set_rate(double sampleRate) {
	blip_set_rates(core->getAudioChannel(core, 0), core->frequency(core), sampleRate);
	blip_set_rates(core->getAudioChannel(core, 1), core->frequency(core), sampleRate);
}

EMSCRIPTEN_KEEPALIVE void gba_reset(void) { core->reset(core); }

/* Roda um quadro e devolve quantas amostras estéreo ficaram em gba_audio(). */
EMSCRIPTEN_KEEPALIVE int gba_frame(int keys) {
	core->setKeys(core, keys);
	core->runFrame(core);
	blip_t* left = core->getAudioChannel(core, 0);
	blip_t* right = core->getAudioChannel(core, 1);
	int n = blip_samples_avail(left);
	if (n > AUDIO_FRAMES) n = AUDIO_FRAMES;
	blip_read_samples(left, audio, n, 1);
	blip_read_samples(right, audio + 1, n, 1);
	return n;
}

EMSCRIPTEN_KEEPALIVE uint32_t* gba_video(void) {
	static uint32_t rgba[WIDTH * HEIGHT];
	for (int i = 0; i < WIDTH * HEIGHT; ++i) rgba[i] = video[i] | 0xFF000000u;
	return rgba;
}
EMSCRIPTEN_KEEPALIVE int16_t* gba_audio(void) { return audio; }

/* Memória de save do cartucho (arquivo .sav). */
EMSCRIPTEN_KEEPALIVE int gba_save_clone(void) {
	free(saveClone);
	saveClone = NULL;
	return (int) core->savedataClone(core, &saveClone);
}
EMSCRIPTEN_KEEPALIVE void* gba_save_ptr(void) { return saveClone; }

/* Estados rápidos (instantâneo completo da máquina). */
EMSCRIPTEN_KEEPALIVE int gba_state_size(void) { return (int) core->stateSize(core); }
EMSCRIPTEN_KEEPALIVE int gba_state_save(void* out) { return core->saveState(core, out); }
EMSCRIPTEN_KEEPALIVE int gba_state_load(const void* in) { return core->loadState(core, in); }
