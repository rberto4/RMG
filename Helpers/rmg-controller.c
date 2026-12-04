// rmg-controller: legge i controller con la stessa libreria SDL del motore, così RMG li vede come li vedranno i giochi.
//
// Uso: rmg-controller <percorso di libSDL2-2.0.0.dylib>
// Scrive su stdout una riga JSON per ogni novità:
//   {"devices":[{"id":0,"name":"…","guid":"…","gamepad":true,"buttons":12,"hats":1,"axes":[0,0,-32768]}]}
//   {"e":"b","id":0,"i":3,"v":1}      tasto premuto (v=1) o rilasciato (v=0)
//   {"e":"a","id":0,"i":2,"v":-32768} asse
//   {"e":"h","id":0,"i":0,"v":4}      croce direzionale (1 su, 2 destra, 4 giù, 8 sinistra)
// Si chiude da solo quando RMG chiude o si chiude.
//
// Compilato per Intel (x86_64) perché la libreria del motore è solo Intel: gira con Rosetta, come i giochi.

#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

typedef struct { uint8_t data[16]; } GUID;
typedef union { uint32_t type; uint8_t raw[64]; } Event;

static int (*SDL_Init)(uint32_t);
static int (*SDL_NumJoysticks)(void);
static const char *(*SDL_JoystickNameForIndex)(int);
static GUID (*SDL_JoystickGetDeviceGUID)(int);
static void (*SDL_JoystickGetGUIDString)(GUID, char *, int);
static int (*SDL_IsGameController)(int);
static void *(*SDL_JoystickOpen)(int);
static int32_t (*SDL_JoystickInstanceID)(void *);
static void *(*SDL_JoystickFromInstanceID)(int32_t);
static int32_t (*SDL_JoystickGetDeviceInstanceID)(int);
static void (*SDL_JoystickClose)(void *);
static int (*SDL_JoystickNumAxes)(void *);
static int (*SDL_JoystickNumButtons)(void *);
static int (*SDL_JoystickNumHats)(void *);
static int16_t (*SDL_JoystickGetAxis)(void *, int);
static int (*SDL_WaitEventTimeout)(Event *, int);
static const char *(*SDL_GetError)(void);

#define INIT_JOYSTICK 0x00000200u
#define INIT_GAMECONTROLLER 0x00002000u
#define INIT_EVENTS 0x00004000u
#define JOYAXISMOTION 0x600
#define JOYHATMOTION 0x602
#define JOYBUTTONDOWN 0x603
#define JOYBUTTONUP 0x604
#define JOYDEVICEADDED 0x605
#define JOYDEVICEREMOVED 0x606

static void json_string(const char *s) {
    putchar('"');
    for (; s && *s; s++) {
        unsigned char c = (unsigned char)*s;
        if (c == '"' || c == '\\') printf("\\%c", c);
        else if (c < 0x20) printf("\\u%04x", c);
        else putchar(c);
    }
    putchar('"');
}

static void print_devices(void) {
    int n = SDL_NumJoysticks();
    int first = 1;
    printf("{\"devices\":[");
    for (int i = 0; i < n; i++) {
        // Aperto una volta sola, per ricevere i suoi eventi; si chiude quando viene scollegato.
        void *js = SDL_JoystickFromInstanceID(SDL_JoystickGetDeviceInstanceID(i));
        if (!js) js = SDL_JoystickOpen(i);
        if (!js) continue;
        char guid[64] = "";
        SDL_JoystickGetGUIDString(SDL_JoystickGetDeviceGUID(i), guid, sizeof guid);
        printf("%s{\"id\":%d,\"name\":", first ? "" : ",", SDL_JoystickInstanceID(js));
        json_string(SDL_JoystickNameForIndex(i));
        printf(",\"guid\":\"%s\",\"gamepad\":%s,\"buttons\":%d,\"hats\":%d,\"axes\":[", guid,
               SDL_IsGameController(i) ? "true" : "false", SDL_JoystickNumButtons(js), SDL_JoystickNumHats(js));
        int axes = SDL_JoystickNumAxes(js);
        for (int a = 0; a < axes; a++) printf("%s%d", a ? "," : "", SDL_JoystickGetAxis(js, a));
        printf("]}");
        first = 0;
    }
    printf("]}\n");
    fflush(stdout);
}

#define LOAD(name) if (!(*(void **)&name = dlsym(lib, #name))) { fprintf(stderr, "manca %s\n", #name); return 2; }

int main(int argc, char **argv) {
    if (argc < 2) { fprintf(stderr, "uso: rmg-controller <libSDL2>\n"); return 2; }
    void *lib = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    if (!lib) { fprintf(stderr, "%s\n", dlerror()); return 2; }
    LOAD(SDL_Init) LOAD(SDL_NumJoysticks) LOAD(SDL_JoystickNameForIndex) LOAD(SDL_JoystickGetDeviceGUID)
    LOAD(SDL_JoystickGetGUIDString) LOAD(SDL_IsGameController) LOAD(SDL_JoystickOpen) LOAD(SDL_JoystickInstanceID)
    LOAD(SDL_JoystickFromInstanceID) LOAD(SDL_JoystickGetDeviceInstanceID) LOAD(SDL_JoystickClose) LOAD(SDL_JoystickNumAxes) LOAD(SDL_JoystickNumButtons)
    LOAD(SDL_JoystickNumHats) LOAD(SDL_JoystickGetAxis) LOAD(SDL_WaitEventTimeout) LOAD(SDL_GetError)

    // Nessuna finestra: gli eventi dei controller devono arrivare comunque.
    setenv("SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS", "1", 1);
    if (SDL_Init(INIT_JOYSTICK | INIT_GAMECONTROLLER | INIT_EVENTS) != 0) {
        fprintf(stderr, "SDL_Init: %s\n", SDL_GetError());
        return 3;
    }
    print_devices();

    pid_t parent = getppid();
    Event ev;
    for (;;) {
        if (getppid() != parent) return 0; // RMG non c'è più
        if (!SDL_WaitEventTimeout(&ev, 300)) continue;
        int32_t which;
        memcpy(&which, ev.raw + 8, 4);
        switch (ev.type) {
        case JOYDEVICEADDED:
            print_devices();
            break;
        case JOYDEVICEREMOVED: {
            void *js = SDL_JoystickFromInstanceID(which);
            if (js) SDL_JoystickClose(js);
            print_devices();
            break;
        }
        case JOYBUTTONDOWN:
        case JOYBUTTONUP:
            printf("{\"e\":\"b\",\"id\":%d,\"i\":%d,\"v\":%d}\n", which, ev.raw[12], ev.type == JOYBUTTONDOWN);
            fflush(stdout);
            break;
        case JOYHATMOTION:
            printf("{\"e\":\"h\",\"id\":%d,\"i\":%d,\"v\":%d}\n", which, ev.raw[12], ev.raw[13]);
            fflush(stdout);
            break;
        case JOYAXISMOTION: {
            int16_t v;
            memcpy(&v, ev.raw + 16, 2);
            printf("{\"e\":\"a\",\"id\":%d,\"i\":%d,\"v\":%d}\n", which, ev.raw[12], v);
            fflush(stdout);
            break;
        }
        }
    }
}
