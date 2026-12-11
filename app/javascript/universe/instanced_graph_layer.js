import {
  BufferGeometry, Color, Float32BufferAttribute, Group, InstancedMesh, LineBasicMaterial,
  LineSegments, Matrix4, MeshBasicMaterial, Raycaster, SphereGeometry, Vector2,
} from "three";

export class InstancedGraphLayer {
  constructor(container, camera, scene, nodes, links, style, onPick) {
    this.container = container;
    this.camera = camera;
    this.scene = scene;
    this.nodes = nodes;
    this.byId = new Map(nodes.map(node => [node.id, node]));
    this.links = links.filter(link => this.byId.has(link.source) && this.byId.has(link.target));
    this.style = style;
    this.onPick = onPick;
    this.group = new Group();
    this.sphere = new SphereGeometry(1, 8, 6);
    this.bodyMaterial = new MeshBasicMaterial();
    this.outlineMaterial = new MeshBasicMaterial({ wireframe: true, transparent: true, opacity: 0.75 });
    this.deletedMaterial = new MeshBasicMaterial({ transparent: true, opacity: 0.26 });
    const active = nodes.filter(node => node.change !== "deleted");
    this.bodies = this.makeInstances(active, this.bodyMaterial, 1, style.node);
    this.outlines = this.makeInstances(active.filter(style.mark), this.outlineMaterial, 1.12, style.mark);
    this.deleted = this.makeInstances(nodes.filter(node => node.change === "deleted"), this.deletedMaterial, 1, style.mark);

    const points = this.links.flatMap(link => [this.byId.get(link.source), this.byId.get(link.target)]
      .flatMap(node => [node.x, node.y, node.z]));
    this.edgeGeometry = new BufferGeometry();
    this.edgeGeometry.setAttribute("position", new Float32BufferAttribute(points, 3));
    this.edgeGeometry.setAttribute("color", new Float32BufferAttribute(new Float32Array(points.length), 3));
    this.edgeMaterial = new LineBasicMaterial({ vertexColors: true, transparent: true, opacity: 0.65 });
    this.group.add(new LineSegments(this.edgeGeometry, this.edgeMaterial));
    this.scene.add(this.group);
    this.highlight(new Set());

    this.raycaster = new Raycaster();
    this.pointerDown = event => { this.down = [event.clientX, event.clientY]; };
    this.pointerUp = event => this.pick(event);
    container.addEventListener("pointerdown", this.pointerDown);
    container.addEventListener("pointerup", this.pointerUp);
  }

  makeInstances(nodes, material, scale, getColor) {
    const mesh = new InstancedMesh(this.sphere, material, nodes.length);
    const matrix = new Matrix4();
    const color = new Color();
    nodes.forEach((node, index) => {
      const radius = this.style.radius(node) * scale;
      matrix.makeScale(radius, radius, radius).setPosition(node.x, node.y, node.z);
      mesh.setMatrixAt(index, matrix);
      mesh.setColorAt(index, color.set(getColor(node)));
    });
    mesh.computeBoundingSphere();
    this.group.add(mesh);
    return { mesh, nodes };
  }

  highlight(active) {
    const color = new Color();
    const dark = active.size > 0;
    this.bodies.nodes.forEach((node, index) => {
      this.bodies.mesh.setColorAt(index, color.set(dark && !active.has(node.id) ? "#324461" : this.style.node(node)));
    });
    if (this.bodies.mesh.instanceColor) this.bodies.mesh.instanceColor.needsUpdate = true;

    const colors = this.edgeGeometry.getAttribute("color");
    this.links.forEach((link, index) => {
      const dimmed = dark && !(active.has(link.source) && active.has(link.target));
      color.set(dimmed ? "#293b55" : this.style.link(link));
      colors.setXYZ(index * 2, color.r, color.g, color.b);
      colors.setXYZ(index * 2 + 1, color.r, color.g, color.b);
    });
    colors.needsUpdate = true;
  }

  pick(event) {
    if (event.button !== 0 || !this.down) return;
    const [x, y] = this.down;
    this.down = null;
    if (Math.hypot(x - event.clientX, y - event.clientY) > 5) return;

    const bounds = this.container.getBoundingClientRect();
    const pointer = new Vector2(
      2 * (event.clientX - bounds.left) / bounds.width - 1,
      1 - 2 * (event.clientY - bounds.top) / bounds.height,
    );
    this.raycaster.setFromCamera(pointer, this.camera);
    const hit = this.raycaster.intersectObject(this.bodies.mesh)[0];
    if (hit) this.onPick(this.bodies.nodes[hit.instanceId].id);
  }

  destroy() {
    this.container.removeEventListener("pointerdown", this.pointerDown);
    this.container.removeEventListener("pointerup", this.pointerUp);
    this.scene.remove(this.group);
    this.bodies.mesh.dispose();
    this.outlines.mesh.dispose();
    this.deleted.mesh.dispose();
    this.sphere.dispose();
    this.edgeGeometry.dispose();
    this.bodyMaterial.dispose();
    this.outlineMaterial.dispose();
    this.deletedMaterial.dispose();
    this.edgeMaterial.dispose();
  }
}
