const { test, expect } = require("@playwright/test");
const { build } = require("esbuild");

test.skip(process.env.RUN_PERFORMANCE !== "1", "Set RUN_PERFORMANCE=1 for the benchmark.");

test("renders 1000 nodes and 2000 edges within 3 seconds at the warm median", async ({ page }) => {
  const bundle = await build({
    stdin: {
      contents: `
        import { GraphRenderer } from "./app/javascript/universe/graph_renderer";
        const renderer = new GraphRenderer(document.querySelector("#graph"), id => { window.lastPick = id; });
        const nodes = Array.from({ length: 1000 }, (_, i) => ({
          id: "n"+i, stable_key: String(i), label: "File "+i, size: 8, language: "ruby",
          x: (i % 20) * 18 - 180, y: (Math.floor(i / 20) % 10) * 18 - 90,
          z: Math.floor(i / 200) * 18 - 36
        }));
        const links = nodes.flatMap((n, i) => [1, 2].map(step => ({
          source: n.id, target: nodes[(i + step) % nodes.length].id, kind: "imports"
        })));
        window.measure = async () => {
          const samples = [];
          for (let i = 0; i < 6; i++) {
            const started = performance.now();
            renderer.render({ nodes, links }, "bench", true);
            await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
            if (renderer.graph.renderer().info.render.calls === 0) throw new Error("Frame did not draw");
            if (i > 0) samples.push(performance.now() - started);
          }
          const first = performance.now();
          let frames = 0;
          await new Promise(resolve => {
            function render(t) {
              frames++;
              const angle = (t - first) / 400;
              renderer.graph.cameraPosition({ x: 490 * Math.sin(angle), y: 0, z: 490 * Math.cos(angle) },
                { x: 0, y: 0, z: 0 }, 0);
              if (t - first > 2000) resolve();
              else requestAnimationFrame(render);
            }
            requestAnimationFrame(render);
          });
          renderer.reset();
          return { median: samples.sort((a, b) => a - b)[2], fps: frames / ((performance.now() - first) / 1000) };
        };
      `,
      resolveDir: process.cwd(),
    },
    bundle: true,
    write: false,
  });
  await page.setContent('<main id="graph" style="width: 960px; height: 600px"></main>');
  await page.addScriptTag({ content: bundle.outputFiles[0].text });
  const { median, fps } = await page.evaluate(() => window.measure());
  const gpu = await page.locator("#graph canvas").evaluate(canvas => {
    const gl = canvas.getContext("webgl2");
    const info = gl?.getExtension("WEBGL_debug_renderer_info");
    return info ? gl.getParameter(info.UNMASKED_RENDERER_WEBGL) : "WebGL renderer";
  });
  process.stdout.write(`Warm first-frame median: ${Math.round(median)}ms; orbit: ${fps.toFixed(1)} fps (${gpu})\n`);
  expect(median).toBeLessThanOrEqual(3000);
  await page.locator("#graph").click({ position: { x: 480, y: 300 } });
  expect(await page.evaluate(() => window.lastPick)).toMatch(/^n[0-9]+$/);
});
