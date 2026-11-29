#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0, r16ui) uniform restrict uimage2DArray voxel_data;
layout(set = 1, binding = 0, rgba32f) uniform restrict image2DArray cascade_data;
layout(set = 2, binding = 0, rgba32f) uniform restrict image2D col_data;
layout(set = 3, binding = 0, rgba32f) uniform restrict image2DArray ray_direction_data;
layout(set = 4, binding = 0, rg32f) uniform restrict image2DArray ray_dot_data;
layout(set = 5, binding = 0, rgba32f) uniform restrict image2DArray cascade_inbetweens;

layout(set = 6, binding = 0, std430) restrict buffer NearbyChunks {
    int chunks[64];
} nearby_chunks;

layout(push_constant, std430) uniform Params {
	int starting_rays;
	int starting_length;
    int vox_chunk_size;
    int cascade_index;
    int cascades;
    int invocations_sqrt;
    vec3 start_pos;
    vec3 base_dimensions;
} params;

vec3 getEffectiveChunkSize(int cascade_index) {
    float chunk_size_f = float(params.vox_chunk_size);
	// basically it goes 96x96x96, 48x96x48, 48x24x48, 24x24x24...
	// to shrink down 4x every cascade to keep up with the rays going up 4x
    vec3 effective_chunk_size = vec3(
        cascade_index % 3 == 0 ? chunk_size_f : chunk_size_f / 2.0,
        cascade_index % 3 == 2 ? chunk_size_f / 4.0 : chunk_size_f,
        cascade_index % 3 == 0 ? chunk_size_f : chunk_size_f / 2.0
    );    
    effective_chunk_size /= float(1 << 2 * int(floor(float(cascade_index) / 3.0)));
    return effective_chunk_size;
}

ivec2 worldPosToVoxelTextCoords(ivec3 world_pos) {
    ivec3 text_size = imageSize(voxel_data);
    
    int voxel_index = world_pos.x + world_pos.y * params.vox_chunk_size + world_pos.z * params.vox_chunk_size * params.vox_chunk_size;
    // voxel start multiplied by how many faces (pixels) are in a voxel
    voxel_index *= 6;
    int x = voxel_index % text_size.x;
    int y = int(floor(float(voxel_index) / float(text_size.x)));

    return ivec2(x, y);
}

ivec2 indexToTextPos(int index) {
    ivec3 text_size = imageSize(voxel_data);

    int x = index % text_size.x;
    int y = int(floor(float(index) / float(text_size.x)));
    return ivec2(x, y);
}

vec3 rayTextToVoxelCoords(ivec2 text_pos, int cascade_index) {
    int voxel_index = text_pos.x + text_pos.y * params.invocations_sqrt * 8;
    voxel_index = int(float(voxel_index) / 6.0 / float(1 << 2 * cascade_index));

    vec3 effective_chunk_size = getEffectiveChunkSize(cascade_index);
    vec3 dimensions = params.base_dimensions * effective_chunk_size / params.vox_chunk_size;

    float x = float(voxel_index % int(dimensions.x));
    float y = float(voxel_index % int(dimensions.x * dimensions.y)) / dimensions.x;
    float z = float(voxel_index % int(dimensions.x * dimensions.y * dimensions.z)) / dimensions.x / dimensions.y;

    vec3 pos = vec3(x, y, z) * float(params.vox_chunk_size) / effective_chunk_size;

    return pos + vec3(0.5);
}

int getChunk(ivec3 pos) {
    ivec3 chunk = ivec3(floor(pos.x / 96.0), floor(pos.y / 96.0), floor(pos.z / 96.0)) + ivec3(1, 1, 1);
    int chunk_index = nearby_chunks.chunks[chunk.x + chunk.y * 4 + chunk.z * 16];
    return chunk_index;
}

ivec3 isCorner(int voxel_index, int cascade_index) {    
    vec3 effective_chunk_size = getEffectiveChunkSize(cascade_index);
    voxel_index = int(float(voxel_index) / 6.0 / float(1 << 2 * cascade_index));
    
    return ivec3(
        voxel_index % int(effective_chunk_size.x) == int(effective_chunk_size.x) - 1 ? 0 : 1,
        int(float(voxel_index % int(effective_chunk_size.x * effective_chunk_size.y)) / effective_chunk_size.x) == int(effective_chunk_size.y) - 1 ? 0 : 1,
        int(float(voxel_index % int(effective_chunk_size.x * effective_chunk_size.y * effective_chunk_size.z)) / effective_chunk_size.x / effective_chunk_size.y) == int(effective_chunk_size.z) - 1 ? 0 : 1
    );
}

int[8] getNearbyPoints(int starting_point, int cascade_index, ivec3 corner) {
    int rays = params.starting_rays << (cascade_index * 2);
    vec3 effective_chunk_size = getEffectiveChunkSize(cascade_index);

    int x_spacing = rays * corner.x;
    int y_spacing = rays * int(effective_chunk_size.x) * corner.y;
    int z_spacing = rays * int(effective_chunk_size.x) * int(effective_chunk_size.y) * corner.z;

    return int[8](
        starting_point, 
        starting_point + x_spacing,
        starting_point + y_spacing,
        starting_point + y_spacing + x_spacing,
        starting_point + z_spacing,
        starting_point + x_spacing + z_spacing,
        starting_point + y_spacing + z_spacing,
        starting_point + x_spacing + y_spacing + z_spacing
    );
}

int voxelCoordsToIndex(vec3 coords, int cascade_index) {
    int rays = params.starting_rays << (cascade_index * 2);
    vec3 effective_chunk_size = getEffectiveChunkSize(cascade_index);

    vec3 center = vec3(0.5);
    coords -= center;

    coords *= effective_chunk_size / vec3(float(params.vox_chunk_size));

    coords = floor(coords);

    int index = int(coords.x) + int(coords.y) * int(effective_chunk_size) + int(coords.z) * int(effective_chunk_size.x) * int(effective_chunk_size.y);
    index *= rays;

    return index;
}

vec4 sampleWorld(ivec3 pos) {    
    int chunk_index = getChunk(pos);
    if (chunk_index == -1) {
        return vec4(0.0);
    }
    ivec3 local_pos = pos % params.vox_chunk_size; 
    
    ivec3 sample_pos = ivec3(worldPosToVoxelTextCoords(local_pos), chunk_index);
    int col_index = int(imageLoad(voxel_data, sample_pos).x);
    ivec2 col_text_pos = ivec2(col_index % 256, int(floor(float(col_index) / 256.0)));

    vec4 col = imageLoad(col_data, col_text_pos);
    
    return col;
}

vec4 intersectRay(vec3 ray_start, vec3 offset, int cascade_index) {
    int rays = params.starting_rays << (cascade_index * 2);

    vec3 radiance = vec3(0.0);
    float transmittance = 1.0;

    int ray_start_length = 1 + int(sign(cascade_index)) * (params.starting_length << (cascade_index - 1));
    int ray_end_length = 1 + (params.starting_length << cascade_index);
    
    for (int i = ray_start_length; i < ray_end_length; i++) {
        vec3 sample_pos = ray_start + offset * float(i);
        vec4 world_data = sampleWorld(ivec3(floor(sample_pos)));

        float current_transmittance = max(transmittance, 0.0);
        radiance += world_data.rgb * current_transmittance;
        // >1 alpha used for emission
        transmittance -= min(world_data.a, 1.0);

        if (transmittance < 0.0)
            break;
    }

    if (radiance != vec3(0.0, 0.0, 0.0)) {
        radiance = normalize(radiance);
    }

    return vec4(radiance, transmittance);
}

void main() {
    ivec3 voxel_text_size = imageSize(voxel_data);

    int rays = params.starting_rays << (params.cascade_index * 2);

    int text_index = int(gl_GlobalInvocationID.x) + int(gl_GlobalInvocationID.y) * params.invocations_sqrt * 8;
    int ray_index = text_index % rays;

    vec3 sample_pos = rayTextToVoxelCoords(ivec2(gl_GlobalInvocationID.xy), params.cascade_index);
    sample_pos += params.start_pos;
    ivec3 local_pos = ivec3(sample_pos) % params.vox_chunk_size;
    int chunk_index = getChunk(ivec3(floor(sample_pos)));

    vec3 offset = imageLoad(ray_direction_data, ivec3(ray_index, 0, params.cascade_index)).rgb;
    vec4 col = intersectRay(sample_pos, offset, params.cascade_index);

    int upper_cascade = params.cascade_index + 1;
    vec4 upper_cascade_color = vec4(0.0);
    if (params.cascade_index != params.cascades - 1) {
        int starting_upper_index = voxelCoordsToIndex(sample_pos, upper_cascade);
        vec3 starting_upper_pos = rayTextToVoxelCoords(indexToTextPos(starting_upper_index), upper_cascade);

        if (sample_pos == starting_upper_pos) {
            for (int ray_num = 0; ray_num < int(float(rays) / 2.0); ray_num += 1) {
                vec4 dot_data = imageLoad(ray_dot_data, ivec3(ray_num, ray_index, params.cascade_index));
                ivec3 text_pos = ivec3(indexToTextPos(int(dot_data.x)), chunk_index);
                if (upper_cascade % 2 == 0) {
                    upper_cascade_color += imageLoad(cascade_data, text_pos) * .25 * dot_data.y;
                }
                else {
                    upper_cascade_color += imageLoad(cascade_inbetweens, text_pos) * .25 * dot_data.y;
                }
            }
        }
        else {
            float x_bias = (sample_pos.x - starting_upper_pos.x);
            float y_bias = (sample_pos.y - starting_upper_pos.y);
            float z_bias = (sample_pos.z - starting_upper_pos.z);

            ivec3 corner = isCorner(starting_upper_index, upper_cascade);
            int[8] points = getNearbyPoints(starting_upper_index, upper_cascade, corner);
            int point = 0;
            for (int z = 0; z < 2; z++) {
                for (int y = 0; y < 2; y++) {
                    for (int x = 0; x < 2; x++) {
                        float bias = max(col.a, 0.0) * ((x == 0 ? 1.0 - x_bias : x_bias) + (y == 0 ? 1.0 - y_bias : y_bias) + (z == 0 ? 1.0 - z_bias : z_bias)) / 3.0;
                        if (upper_cascade != params.cascades) {
                            for (int ray_num = 0; ray_num < int(float(rays) / 2.0); ray_num += 1) {
                                vec4 dot_data = imageLoad(ray_dot_data, ivec3(ray_num, ray_index, params.cascade_index));
                                ivec3 text_pos = ivec3(indexToTextPos(points[point] + int(dot_data.x)), chunk_index);
                                if (upper_cascade % 2 == 0) {
                                    upper_cascade_color += imageLoad(cascade_data, text_pos) * bias * dot_data.y;
                                }
                                else {
                                    upper_cascade_color += imageLoad(cascade_inbetweens, text_pos) * bias * dot_data.y;
                                }                            
                            }
                        }
                        point += 1;
                    }
                }
            }
        }
    }

    if (params.cascade_index != params.cascades - 1) {
        //col.rgb += upper_cascade_color.rgb / float(rays);
    }

    ivec2 save_coords = indexToTextPos(voxelCoordsToIndex(local_pos, params.cascade_index) + ray_index);

    //col.rgb = vec3(.5);
    col.rgb = vec3((chunk_index + 1) % 2, chunk_index % 3, (3 + chunk_index) % 4) / 4.0 + vec3(chunk_index) / 10.0;

    if (params.cascade_index % 2 == 0) {
        imageStore(cascade_data, ivec3(save_coords, chunk_index), col);
    }
    else {
        imageStore(cascade_inbetweens, ivec3(save_coords, 0), col);
    }
}