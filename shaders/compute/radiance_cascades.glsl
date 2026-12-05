#[compute]
#version 450

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0, r16ui) uniform restrict uimage2DArray voxel_data;
layout(set = 1, binding = 0, rgba32f) uniform restrict image2DArray cascade_data;
layout(set = 2, binding = 0, rgba32f) uniform restrict image2D col_data;
layout(set = 3, binding = 0, rgba32f) uniform restrict image2DArray ray_direction_data;
layout(set = 4, binding = 0, rg32f) uniform restrict image2DArray ray_dot_data;
layout(set = 5, binding = 0, rgba32f) uniform restrict image2DArray cascade_inbetweens;
layout(set = 6, binding = 0, rgba32f) uniform restrict image2DArray cascade_inbetweens2;

layout(set = 7, binding = 0, std430) restrict buffer NearbyChunks {
    int chunks[64];
} nearby_chunks;

layout(push_constant, std430) uniform Params {
	int rays;
	int upper_rays;
	int starting_length;
    int vox_chunk_size;
    int cascade_index;
    int cascades;
    int invocations;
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
    effective_chunk_size /= float(1 << (2 * int(floor(float(cascade_index) / 3.0))));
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

vec3 invocationToVoxelCoords(int invocation, int cascade_index, int rays) {
    int leftover = invocation % rays;
    int voxel_index = int(float(invocation - leftover) / float(rays));

    vec3 effective_chunk_size = getEffectiveChunkSize(cascade_index);
    vec3 dimensions = params.base_dimensions * effective_chunk_size / params.vox_chunk_size;

    float x = float(voxel_index % int(dimensions.x));
    float y = floor(float(voxel_index % int(dimensions.x * dimensions.y)) / dimensions.x);
    float z = floor(float(voxel_index) / dimensions.x / dimensions.y);
    
    vec3 pos = vec3(x, y, z) * float(params.vox_chunk_size) / effective_chunk_size;

    return pos;
}

int getChunk(ivec3 pos) {
    ivec3 chunk = ivec3(floor(vec3(pos) / params.vox_chunk_size)) + ivec3(1, 1, 1);
    int chunk_index = nearby_chunks.chunks[chunk.x + chunk.y * 4 + chunk.z * 16];
    return chunk_index;
}

int voxelCoordsToIndex(vec3 coords, int cascade_index, int rays) {
    vec3 effective_chunk_size = getEffectiveChunkSize(cascade_index);

    coords *= effective_chunk_size / vec3(float(params.vox_chunk_size));
    coords = floor(coords);

    int index = int((coords.x + coords.y * effective_chunk_size.x + coords.z * effective_chunk_size.x * effective_chunk_size.y));
    index *= rays;

    return index;
}

ivec2 getSampleInfo(ivec3 pos) {    
    int chunk_index = getChunk(pos);
    if (chunk_index == -1) {
        return ivec2(-1);
    }
    ivec3 local_pos = pos % params.vox_chunk_size; 
    
    ivec3 sample_pos = ivec3(worldPosToVoxelTextCoords(local_pos), chunk_index);
    int col_index = int(imageLoad(voxel_data, sample_pos).x);
    ivec2 col_text_pos = ivec2(col_index % 256, int(floor(float(col_index) / 256.0)));
    col_text_pos.x *= 2;

    return col_text_pos;
}

vec4 intersectRay(vec3 ray_start, vec3 offset, int cascade_index) {
    vec3 radiance = vec3(0.0);
    float transmittance = 1.0;

    int ray_start_length = 1 + int(sign(cascade_index)) * (params.starting_length << (cascade_index - 1));
    int ray_end_length = 1 + (params.starting_length << cascade_index);
    
    for (int i = ray_start_length; i < ray_end_length; i++) {
        ivec3 sample_pos = ivec3(floor(ray_start + offset * float(i)));
        ivec2 col_text_pos = getSampleInfo(sample_pos);

        vec4 col = imageLoad(col_data, col_text_pos);
        vec4 mat = imageLoad(col_data, col_text_pos + ivec2(1, 0));

        float current_transmittance = max(transmittance, 0.0);
        radiance += col.rgb * current_transmittance * mat.r;
        transmittance -= col.a;


        if (transmittance < 0.0)
            break;
    }

    if (radiance != vec3(0.0, 0.0, 0.0)) {
        radiance = normalize(radiance);
    }

    return vec4(radiance, transmittance);
}

void main() {
    int invocation = int(gl_GlobalInvocationID.x) + int(gl_GlobalInvocationID.y) * int(gl_WorkGroupSize.x) * int(gl_NumWorkGroups.x);
    if (invocation > params.invocations - 2) {
        return;
    }

    int ray_index = invocation % params.rays;

    vec3 global_pos = invocationToVoxelCoords(invocation, params.cascade_index, params.rays);
    global_pos += params.start_pos;
    vec3 local_pos = vec3(ivec3(floor(global_pos)) % params.vox_chunk_size) + vec3(0.5);
    int chunk_index = getChunk(ivec3(global_pos));

    ivec3 chunk = ivec3(floor(global_pos / params.vox_chunk_size));
    int chunk_num = chunk.x + chunk.y * 2 + chunk.z * 4;

    vec3 offset = imageLoad(ray_direction_data, ivec3(ray_index, 0, params.cascade_index)).rgb;
    vec4 col = intersectRay(global_pos + vec3(0.5), offset, params.cascade_index);

    int upper_cascade = params.cascade_index + 1;
    vec4 upper_cascade_color = vec4(0.0);
    if (params.cascade_index != params.cascades - 1) {
        vec3 effective_chunk_size = getEffectiveChunkSize(params.cascade_index);
        vec3 effective_upper_chunk_size = getEffectiveChunkSize(upper_cascade);
        vec3 upper_spacing = vec3(params.vox_chunk_size) / effective_upper_chunk_size;

        vec3 ratio = effective_upper_chunk_size / effective_chunk_size;
        vec3 starting_upper_pos = floor(global_pos * ratio) / ratio;

        float x_bias = (global_pos.x - starting_upper_pos.x);
        float y_bias = (global_pos.y - starting_upper_pos.y);
        float z_bias = (global_pos.z - starting_upper_pos.z);

        for (int z = 0; z < 2; z++) {
            for (int y = 0; y < 2; y++) {
                for (int x = 0; x < 2; x++) {
                    vec3 upper_pos = starting_upper_pos + vec3(upper_spacing.x * x, upper_spacing.y * y, upper_spacing.z * z);
                    ivec3 upper_chunk = ivec3(floor(upper_pos / params.vox_chunk_size));
                    int upper_chunk_num = upper_chunk.x + upper_chunk.y * 2 + upper_chunk.z * 4;
                    upper_pos = vec3(ivec3(upper_pos) % params.vox_chunk_size);
                    int index = voxelCoordsToIndex(upper_pos, upper_cascade, params.upper_rays);

                    float bias = max(col.a, 0.0) * ((x == 0 ? 1.0 - x_bias : x_bias) + (y == 0 ? 1.0 - y_bias : y_bias) + (z == 0 ? 1.0 - z_bias : z_bias)) / 3.0;
                    for (int ray_num = 0; ray_num < int(float(params.upper_rays) / 2.0); ray_num += 1) {
                        vec4 dot_data = imageLoad(ray_dot_data, ivec3(ray_num, ray_index, params.cascade_index));
                        ivec2 text_pos = ivec2(indexToTextPos(index + int(dot_data.x)));
                        if (upper_cascade % 2 == 0) {
                            upper_cascade_color += imageLoad(cascade_inbetweens, ivec3(text_pos, upper_chunk_num)) * bias * dot_data.y;
                        }
                        else {
                            upper_cascade_color += imageLoad(cascade_inbetweens2, ivec3(text_pos, upper_chunk_num)) * bias * dot_data.y;
                        }                            
                    }
                }
            }
        }
    }
    
    col.rgb = params.cascade_index == 0 ? col.rgb / 1.5 : col.rgb;
    col.rgb += upper_cascade_color.rgb / float(params.upper_rays) * 1.2;
    
    ivec2 save_coords = indexToTextPos(voxelCoordsToIndex(local_pos, params.cascade_index, params.rays) + ray_index);

    if (params.cascade_index == 0) {
        ivec2 col_text_pos = getSampleInfo(ivec3(global_pos)); 

        vec4 cola = imageLoad(col_data, col_text_pos);
        vec4 mat = imageLoad(col_data, col_text_pos + ivec2(1, 0));

        col.rgb += cola.rgb * sqrt(mat.r);
        col.rgb = col.rgb * cola.rgb;

        imageStore(cascade_data, ivec3(save_coords, chunk_index), col);
    }
    else if (params.cascade_index % 2 == 0) {
        imageStore(cascade_inbetweens, ivec3(save_coords, chunk_num), col);
    }
    else {
        imageStore(cascade_inbetweens2, ivec3(save_coords, chunk_num), col);
    }
}