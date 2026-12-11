const std = @import("std");
const Sphere = @import("Sphere.zig").Sphere;
const Material = @import("Material.zig").Material;
const AABB = @import("AABB.zig").AABB;
const BVHNode = @import("BVHNode.zig").BVHNode;
const BVHRef = @import("BVHNode.zig").Ref;

pub const Scene = struct {
    allocator: std.mem.Allocator,
    spheres: std.ArrayList(Sphere),
    materials: std.ArrayList(Material),
    bvh_nodes: std.ArrayList(BVHNode),
    bbox: AABB,
    root_node: BVHRef,

    pub fn init(allocator: std.mem.Allocator) Scene {
        return .{
            .allocator = allocator,
            .spheres = .empty,
            .materials = .empty,
            .bvh_nodes = .empty,
            .bbox = AABB.empty(),
            .root_node = undefined,
        };
    }

    pub fn buildBVH(self: *Scene) !void {
        if (self.spheres.items.len == 0) {
            self.root_node = .{ .kind = .none, .index = 0 };
            return;
        }

        const indices = try self.allocator.alloc(BVHRef, self.spheres.items.len);
        defer self.allocator.free(indices);

        for (indices, 0..) |*index, i| {
            index.*.kind = .sphere;
            index.*.index = @intCast(i);
        }

        var root: BVHRef = undefined;
        try self.buildRange(indices, 0, indices.len, &root);
        self.root_node = root;
    }

    fn buildRange(self: *Scene, refs: []BVHRef, start: usize, end: usize, out: *BVHRef) !void {
        const span = end - start;

        if (span == 1) {
            out.* = refs[start];
            return;
        } else {
            var bbox = AABB.empty();
            for (start..end) |index| {
                bbox = AABB.initFromAABB(bbox, self.spheres.items[refs[index].index].bbox);
            }

            const axis = bbox.longestAxis();
            self.sortByAxis(refs[start..end], axis);
            const mid = (end - start) / 2 + start;
            var left: BVHRef = undefined;
            var right: BVHRef = undefined;
            try self.buildRange(refs, start, mid, &left);
            try self.buildRange(refs, mid, end, &right);

            const node_index: u32 = @intCast(self.bvh_nodes.items.len);

            try self.bvh_nodes.append(self.allocator, .{
                .bbox = bbox,
                .lhs = left,
                .rhs = right,
            });

            out.* = .{
                .kind = .node,
                .index = node_index,
            };
        }
    }

    pub fn deinit(self: *Scene) void {
        self.spheres.deinit(self.allocator);
        self.materials.deinit(self.allocator);
        self.bvh_nodes.deinit(self.allocator);
    }

    pub fn addSphere(self: *Scene, sphere: Sphere) !void {
        try self.spheres.append(self.allocator, sphere);
        self.bbox = AABB.initFromAABB(self.bbox, sphere.bbox);
    }

    pub fn addSpheres(self: *Scene, spheres: []const Sphere) !void {
        try self.spheres.appendSlice(self.allocator, spheres);

        for (spheres) |sphere| {
            self.bbox = AABB.initFromAABB(self.bbox, sphere.bbox);
        }
    }

    pub fn addMaterial(self: *Scene, material: Material) !u32 {
        const index: u32 = @intCast(self.materials.items.len);
        try self.materials.append(self.allocator, material);
        return index;
    }

    pub fn addMaterials(self: *Scene, materials: []const Material) !void {
        try self.materials.appendSlice(self.allocator, materials);
    }

    pub fn spheresCount(self: *const Scene) usize {
        return self.spheres.items.len;
    }

    pub fn materialsCount(self: *const Scene) usize {
        return self.materials.items.len;
    }

    pub fn sortByAxis(scene: *const Scene, refs: []BVHRef, axis: usize) void {
        const Context = struct {
            scene: *const Scene,
            axis: usize,

            fn lessThan(ctx: @This(), a: BVHRef, b: BVHRef) bool {
                const box1 = ctx.scene.spheres.items[a.index].bbox.axisInterval(ctx.axis);
                const box2 = ctx.scene.spheres.items[b.index].bbox.axisInterval(ctx.axis);
                return box1.min < box2.min;
            }
        };

        std.mem.sort(BVHRef, refs, Context{ .scene = scene, .axis = axis }, Context.lessThan);
    }
};
