/* vkloop.c -- offscreen Vulkan in a loop, for vkjob.sh: each pass records a 16 MB vkCmdFillBuffer, submits it
 * and waits on its fence (5 s at most). Once a second it prints the guest's uptime, the passes that second and
 * the first error, if any. A lost device is made again (a new instance and device), so the log shows whether
 * Vulkan comes back. No window system: venus' display import is not needed.
 *   cc -O2 -o vkloop vkloop.c -lvulkan; ./vkloop SECONDS */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <vulkan/vulkan.h>

static double now(void) { struct timespec t; clock_gettime(CLOCK_BOOTTIME, &t); return t.tv_sec + t.tv_nsec / 1e9; }

struct gpu { VkInstance in; VkDevice dev; VkQueue q; VkCommandPool pool; VkCommandBuffer cb; VkBuffer buf;
             VkDeviceMemory mem; VkFence fence; };

static VkResult up(struct gpu *g) {
    memset(g, 0, sizeof *g);
    VkApplicationInfo app = { VK_STRUCTURE_TYPE_APPLICATION_INFO, 0, "vkloop", 1, 0, 0, VK_API_VERSION_1_1 };
    VkInstanceCreateInfo ici = { VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, 0, 0, &app };
    VkResult r = vkCreateInstance(&ici, 0, &g->in); if (r) return r;
    uint32_t n = 1; VkPhysicalDevice pd; r = vkEnumeratePhysicalDevices(g->in, &n, &pd); if (r < 0 || !n) return r ? r : -1;
    float pri = 1; VkDeviceQueueCreateInfo qci = { VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, 0, 0, 0, 1, &pri };
    VkDeviceCreateInfo dci = { VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, 0, 0, 1, &qci };
    if ((r = vkCreateDevice(pd, &dci, 0, &g->dev))) return r;
    vkGetDeviceQueue(g->dev, 0, 0, &g->q);
    VkCommandPoolCreateInfo pci = { VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, 0,
                                    VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT, 0 };
    if ((r = vkCreateCommandPool(g->dev, &pci, 0, &g->pool))) return r;
    VkCommandBufferAllocateInfo cai = { VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, 0, g->pool,
                                        VK_COMMAND_BUFFER_LEVEL_PRIMARY, 1 };
    if ((r = vkAllocateCommandBuffers(g->dev, &cai, &g->cb))) return r;
    VkBufferCreateInfo bci = { VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, 0, 0, 16 << 20, VK_BUFFER_USAGE_TRANSFER_DST_BIT };
    if ((r = vkCreateBuffer(g->dev, &bci, 0, &g->buf))) return r;
    VkMemoryRequirements mr; vkGetBufferMemoryRequirements(g->dev, g->buf, &mr);
    VkPhysicalDeviceMemoryProperties mp; vkGetPhysicalDeviceMemoryProperties(pd, &mp);
    uint32_t t = 0; while (t < mp.memoryTypeCount && !(mr.memoryTypeBits & (1u << t))) t++;
    VkMemoryAllocateInfo mai = { VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, 0, mr.size, t };
    if ((r = vkAllocateMemory(g->dev, &mai, 0, &g->mem))) return r;
    if ((r = vkBindBufferMemory(g->dev, g->buf, g->mem, 0))) return r;
    VkFenceCreateInfo fci = { VK_STRUCTURE_TYPE_FENCE_CREATE_INFO };
    return vkCreateFence(g->dev, &fci, 0, &g->fence);
}

static void down(struct gpu *g) {   /* after a lost device: let the objects go, then the device and instance */
    if (g->dev) { vkDeviceWaitIdle(g->dev); vkDestroyDevice(g->dev, 0); }
    if (g->in) vkDestroyInstance(g->in, 0);
    memset(g, 0, sizeof *g);
}

/* VKDIAG=1: after a fence wait times out, where is the work? Poll the fence alone for 3 s, then make one call that
 * goes to the host and back (venus answers vkGetDeviceMemoryCommitment there, which wakes its ring thread), then
 * poll 3 s more. */
static double poll_fence(struct gpu *g, double secs) {
    double t0 = now();
    while (now() - t0 < secs) {
        if (vkGetFenceStatus(g->dev, g->fence) == VK_SUCCESS) return now() - t0;
        struct timespec t = { 0, 1000000 }; nanosleep(&t, 0);
    }
    return -1;
}
static void diag(struct gpu *g) {
    double alone = poll_fence(g, 3), call = -1, after = -1;
    if (alone < 0) {
        VkDeviceSize c; double t0 = now();
        vkGetDeviceMemoryCommitment(g->dev, g->mem, &c);
        call = now() - t0; after = poll_fence(g, 3);
    }
    printf("VKDIAG %.2f alone %.3f call %.3f after %.3f\n", now(), alone, call, after); fflush(stdout);
}

static VkResult pass(struct gpu *g, uint32_t v) {
    VkCommandBufferBeginInfo bi = { VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, 0,
                                    VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT };
    VkResult r = vkBeginCommandBuffer(g->cb, &bi); if (r) return r;
    vkCmdFillBuffer(g->cb, g->buf, 0, VK_WHOLE_SIZE, v);
    if ((r = vkEndCommandBuffer(g->cb))) return r;
    VkSubmitInfo si = { VK_STRUCTURE_TYPE_SUBMIT_INFO, 0, 0, 0, 0, 1, &g->cb };
    if ((r = vkQueueSubmit(g->q, 1, &si, g->fence))) return r;
    r = vkWaitForFences(g->dev, 1, &g->fence, VK_TRUE, 5000000000ull);
    if (r == VK_TIMEOUT && getenv("VKDIAG")) diag(g);
    vkResetFences(g->dev, 1, &g->fence);
    return r;
}

int main(int argc, char **argv) {
    double end = now() + (argc > 1 ? atof(argv[1]) : 360), sec = now() + 1;
    struct gpu g; VkResult r = up(&g), first = r;
    unsigned ok = 0, lost = 0; uint32_t v = 0;
    if (r) printf("VKLOOP %.2f up failed %d\n", now(), r);
    while (now() < end) {
        if (!g.dev || r) { down(&g); r = up(&g); if (r && !first) first = r; }
        if (!r) { r = pass(&g, v++); if (!r) ok++; else { if (!first) first = r; lost += r == VK_ERROR_DEVICE_LOST; } }
        if (r) { struct timespec t = { 0, 200000000 }; nanosleep(&t, 0); }
        if (now() >= sec) {
            printf("VKLOOP %.2f passes %u%s", now(), ok, first ? "" : "\n");
            if (first) printf(" error %d (lost %u)\n", first, lost);
            fflush(stdout); ok = lost = 0; first = 0; sec = now() + 1;
        }
    }
    down(&g);
    return 0;
}
