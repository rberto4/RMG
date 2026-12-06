// rmg-controller: legge i controller con la stessa libreria SDL del motore, così RMG li vede come li vedranno i giochi.
//
// Uso: rmg-controller <percorso di libSDL2-2.0.0.dylib>          (configurazione: tasti grezzi)
//      rmg-controller --nav <percorso di libSDL2-2.0.0.dylib>    (navigazione: tasti standard A/B/X/Y…)
// Scrive su stdout una riga JSON per ogni novità:
//   {"devices":[{"id":0,"name":"…","guid":"…","gamepad":true,"buttons":12,"hats":1,"axes":[0,0,-32768]}]}
//   {"e":"b","id":0,"i":3,"v":1}      tasto premuto (v=1) o rilasciato (v=0)
//   {"e":"a","id":0,"i":2,"v":-32768} asse
//   {"e":"h","id":0,"i":0,"v":4}      croce direzionale (1 su, 2 destra, 4 giù, 8 sinistra)
// Con --nav scrive solo i controller riconosciuti, con i tasti nella disposizione standard di SDL
// (0 A, 1 B, 2 X, 3 Y, 4 Back, 5 Guide, 6 Start, 9 LB, 10 RB, 11-14 croce su/giù/sinistra/destra):
//   {"pads":[{"id":0,"name":"…","type":4}]}   type: 1-2 Xbox, 3/4/7 PlayStation, 5 Switch Pro, 0 altro
//   {"e":"p","b":0,"v":1}                     tasto premuto (v=1) o rilasciato (v=0)
//   {"e":"s","a":0,"v":-1}                    levetta sinistra: asse 0 orizzontale, 1 verticale; -1, 0 o 1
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
static void *(*SDL_GameControllerOpen)(int);
static void (*SDL_GameControllerClose)(void *);
static void *(*SDL_GameControllerFromInstanceID)(int32_t);
static int (*SDL_GameControllerGetType)(void *);
static const char *(*SDL_GameControllerName)(void *);

#define INIT_JOYSTICK 0x00000200u
#define INIT_GAMECONTROLLER 0x00002000u
#define INIT_EVENTS 0x00004000u
#define JOYAXISMOTION 0x600
#define JOYHATMOTION 0x602
#define JOYBUTTONDOWN 0x603
#define JOYBUTTONUP 0x604
#define JOYDEVICEADDED 0x605
#define JOYDEVICEREMOVED 0x606
#define CAXISMOTION 0x650
#define CBUTTONDOWN 0x651
#define CBUTTONUP 0x652
#define CDEVICEADDED 0x653
#define CDEVICEREMOVED 0x654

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

/// Modalità navigazione: i controller riconosciuti, con tipo (per i simboli dei tasti).
static void print_pads(void) {
    int n = SDL_NumJoysticks(), first = 1;
    printf("{\"pads\":[");
    for (int i = 0; i < n; i++) {
        if (!SDL_IsGameController(i)) continue;
        void *gc = SDL_GameControllerFromInstanceID(SDL_JoystickGetDeviceInstanceID(i));
        if (!gc) gc = SDL_GameControllerOpen(i);
        if (!gc) continue;
        printf("%s{\"id\":%d,\"name\":", first ? "" : ",", SDL_JoystickGetDeviceInstanceID(i));
        json_string(SDL_GameControllerName(gc));
        printf(",\"type\":%d}", SDL_GameControllerGetType(gc));
        first = 0;
    }
    printf("]}\n");
    fflush(stdout);
}

/// Levetta sinistra come quattro direzioni, con isteresi: scatta oltre 20000, si rilascia sotto 12000.
static int stick_state[2];

static void stick(int axis, int value) {
    if (axis > 1) return;
    int now = stick_state[axis];
    if (value > 20000) now = 1;
    else if (value < -20000) now = -1;
    else if (value > -12000 && value < 12000) now = 0;
    if (now == stick_state[axis]) return;
    stick_state[axis] = now;
    printf("{\"e\":\"s\",\"a\":%d,\"v\":%d}\n", axis, now);
    fflush(stdout);
}

static int nav_loop(void) {
    print_pads();
    pid_t parent = getppid();
    Event ev;
    for (;;) {
        if (getppid() != parent) return 0;
        if (!SDL_WaitEventTimeout(&ev, 300)) continue;
        int32_t which;
        memcpy(&which, ev.raw + 8, 4);
        switch (ev.type) {
        case CDEVICEADDED:
            print_pads();
            break;
        case CDEVICEREMOVED: {
            void *gc = SDL_GameControllerFromInstanceID(which);
            if (gc) SDL_GameControllerClose(gc);
            print_pads();
            break;
        }
        case CBUTTONDOWN:
        case CBUTTONUP:
            printf("{\"e\":\"p\",\"b\":%d,\"v\":%d}\n", ev.raw[12], ev.type == CBUTTONDOWN);
            fflush(stdout);
            break;
        case CAXISMOTION: {
            int16_t v;
            memcpy(&v, ev.raw + 16, 2);
            stick(ev.raw[12], v);
            break;
        }
        }
    }
}

#define LOAD(name) if (!(*(void **)&name = dlsym(lib, #name))) { fprintf(stderr, "manca %s\n", #name); return 2; }

int main(int argc, char **argv) {
    int nav = argc > 2 && strcmp(argv[1], "--nav") == 0;
    if (argc < 2 + nav) { fprintf(stderr, "uso: rmg-controller [--nav] <libSDL2>\n"); return 2; }
    void *lib = dlopen(argv[1 + nav], RTLD_NOW | RTLD_LOCAL);
    if (!lib) { fprintf(stderr, "%s\n", dlerror()); return 2; }
    LOAD(SDL_Init) LOAD(SDL_NumJoysticks) LOAD(SDL_JoystickNameForIndex) LOAD(SDL_JoystickGetDeviceGUID)
    LOAD(SDL_JoystickGetGUIDString) LOAD(SDL_IsGameController) LOAD(SDL_JoystickOpen) LOAD(SDL_JoystickInstanceID)
    LOAD(SDL_JoystickFromInstanceID) LOAD(SDL_JoystickGetDeviceInstanceID) LOAD(SDL_JoystickClose) LOAD(SDL_JoystickNumAxes) LOAD(SDL_JoystickNumButtons)
    LOAD(SDL_JoystickNumHats) LOAD(SDL_JoystickGetAxis) LOAD(SDL_WaitEventTimeout) LOAD(SDL_GetError)
    LOAD(SDL_GameControllerOpen) LOAD(SDL_GameControllerClose) LOAD(SDL_GameControllerFromInstanceID)
    LOAD(SDL_GameControllerGetType) LOAD(SDL_GameControllerName)

    // Nessuna finestra: gli eventi dei controller devono arrivare comunque.
    setenv("SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS", "1", 1);
    // SDL trasformerebbe SIGTERM in un evento: RMG deve poter chiudere il lettore subito.
    setenv("SDL_NO_SIGNAL_HANDLERS", "1", 1);
    if (SDL_Init(INIT_JOYSTICK | INIT_GAMECONTROLLER | INIT_EVENTS) != 0) {
        fprintf(stderr, "SDL_Init: %s\n", SDL_GetError());
        return 3;
    }
    if (nav) return nav_loop();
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
