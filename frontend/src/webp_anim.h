#ifndef IRIS_WEBP_ANIM_H
#define IRIS_WEBP_ANIM_H

#include <glib.h>
#include <stdint.h>

typedef struct _IrisWebpAnim IrisWebpAnim;

IrisWebpAnim* iris_webp_anim_new_from_file(const char* path);
void iris_webp_anim_free(IrisWebpAnim* anim);

int iris_webp_anim_get_width(const IrisWebpAnim* anim);
int iris_webp_anim_get_height(const IrisWebpAnim* anim);
uint32_t iris_webp_anim_get_frame_count(const IrisWebpAnim* anim);

GBytes* iris_webp_anim_next_frame(IrisWebpAnim* anim, int* duration_ms);

#endif
