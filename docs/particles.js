'use strict';

// Sample each silhouette once. Only draw during interaction and settling.
(() => {
  let canvas = document.getElementById('particles');
  if (!window.Path2D || !window.ResizeObserver) return;
  const model = document.getElementById('model');
  const choices = [...document.querySelectorAll('#shapes button')];
  const names = ['麦伴小猫', '充电上限', '菜单栏'];
  const motion = matchMedia('(prefers-reduced-motion: reduce)');
  const mouse = matchMedia('(any-hover: hover) and (any-pointer: fine)');
  const outlines = [
    document.querySelector('#cat path').getAttribute('d'),
    'M19 25H74Q84 25 84 35V41H88Q93 41 93 46V54Q93 59 88 59H84V65Q84 75 74 75H19Q9 75 9 65V35Q9 25 19 25Z',
    'M18 19H82Q91 19 91 28V72Q91 81 82 81H18Q9 81 9 72V28Q9 19 18 19Z'
  ];
  const palette = [
    ['#4360ff75','#485ace61','#4053b981','#203a9bad','#3a55ffcc','#162fbdde','#10287bee','#213cffed'],
    ['#b7ceff8e','#b7ccff75','#92a6ff9c','#829affd4','#526effed','#708bffef','#f1f6ffff','#d4e7ffff']
  ];
  const size = 480, scale = size / 100;
  const cache = [];
  function sample(index) {
    if (cache[index]) return cache[index];
    const buf = document.createElement('canvas');
    buf.width = buf.height = size;
    const c = buf.getContext('2d', { willReadFrequently:true });
    c.scale(scale, scale);
    c.fillStyle = '#f00';
    c.fill(new Path2D(outlines[index]));
    c.fillStyle = c.strokeStyle = '#0f0';
    c.lineCap = c.lineJoin = 'round';
    if (index === 0) {
      for (const p of [...document.querySelectorAll('#cat path')].slice(1)) {
        c.lineWidth = Number(p.getAttribute('stroke-width')) * .9;
        c.stroke(new Path2D(p.getAttribute('d')));
      }
    } else if (index === 1) {
      c.fill(new Path2D('M53 31L31 53H44L39 69L62 46H49Z'));
      c.lineWidth = 1.2;
      c.stroke(new Path2D('M20 29H73Q80 29 80 36V64Q80 71 73 71H20Q13 71 13 64V36Q13 29 20 29Z'));
    } else {
      c.lineWidth = 2.4;
      c.stroke(new Path2D('M10 36H90'));
      for (const x of [59,69,79]) {
        c.beginPath(); c.arc(x,28,2.65,0,2*Math.PI); c.fill();
      }
      c.lineWidth = 3.5;
      c.stroke(new Path2D('M23 28H36M54 48L44 58L54 68M64 48V68'));
    }
    const data = c.getImageData(0,0,size,size).data;
    const dist = new Float32Array(size*size);
    const edges = [], marks = [];
    // Two passes yield a bevel along the original vector outline.
    for (let i = size; i < dist.length - size; i++) {
      if (data[4*i+3] < 128) continue;
      dist[i] = Math.min(dist[i-1]+1,dist[i-size]+1,dist[i-size-1]+1.414,dist[i-size+1]+1.414);
    }
    for (let i = dist.length - size - 1; i >= size; i--) {
      if (!dist[i]) continue;
      dist[i] = Math.min(dist[i],dist[i+1]+1,dist[i+size]+1,dist[i+size-1]+1.414,dist[i+size+1]+1.414);
      if (dist[i] === 1) edges.push(i);
      if (data[4*i+1] > 128) marks.push(i);
    }

    let seed = 80417;
    const random = () => ((seed = Math.imul(1664525,seed) + 1013904223 >>> 0) / 4294967296);
    // Each group can be drawn in a single color. Point positions are in model space.
    const groups = palette[0].map(() => []);
    function dot(t,x,y,z,r) { groups[t].push(x,y,z,r); }
    function xy(i) { return [(i % size + random()) / scale - 50, (Math.floor(i/size) + random()) / scale - 50]; }
    function front(x,y,d) {
      const bulge = index === 0 ? 11 * Math.max(0,1 - x*x/1950 - (y-7)*(y-7)/1400) : 1;
      return 4 + 6 * Math.sqrt(1 - Math.pow(1 - Math.min(1, d/8), 2)) + bulge;
    }
    for (let n = 0; n < 39000;) {
      const i = Math.floor(random()*dist.length);
      if (!dist[i]) continue;
      n++;
      const [x,y] = xy(i);
      const d = dist[i] / scale;
      const z = front(x,y,d);
      const shade = (y - x*.38) / 70 + random()*.53;
      const col = d < 1.2 ? 4 : d < 4 ? (shade > .24 ? 4 : 2) : shade > .73 ? 3 : shade > .28 ? 2 : random() > .47 ? 0 : 1;
      dot(col,x,y,z,.105+random()*.14);
    }
    for (let n = 0; n < 15500; n++) {
      const [x,y] = xy(edges[Math.floor(random()*edges.length)]);
      const f = random();
      dot(f < .07 || f > .92 ? 5 : (x + y * .6 > 0 ? 4 : 2),x,y,4 - 12*f,.1 + random()*.14);
    }
    // The smile, eyes and other details sit slightly above the face.
    for (let n = 0; n < (index === 0 ? 7600 : 10200); n++) {
      const i = marks[Math.floor(random()*marks.length)];
      const [x,y] = xy(i);
      const z = front(x,y,dist[i]/scale);
      dot(random() > .34 ? 6 : 7,x,y,z+random()*1.6,.15+random()*.17);
    }
    for (let n = 0; n < 730; n++) {
      const [x,y] = xy(edges[Math.floor(random()*edges.length)]);
      const f = Math.pow(random(),1.7);
      dot(n%3,x+(random()-.5)*f*22,y+(random()-.5)*f*20,random()*20-8,.1+.2*random());
    }
    cache[index] = groups.map(g => new Float32Array(g));
    return cache[index];
  }

  // Upload the point cloud on shape changes only. The same rotation matrix
  // drives the software fallback on browsers with WebGL disabled.
  function gpuRenderer(gl) {
    const program = gl.createProgram();
    function attach(type, source) {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      gl.attachShader(program, shader);
      gl.deleteShader(shader);
    }
    attach(gl.VERTEX_SHADER, `
      attribute vec4 point;
      uniform mat3 rotation;
      uniform vec4 view;
      uniform vec4 tint;
      varying lowp vec4 color;
      varying mediump float diameter;
      void main() {
        vec3 p = rotation * point.xyz;
        float k = view.y * 230.0 / (230.0 - p.z);
        diameter = max(0.83, point.w * k);
        vec2 pos = (p.xy * k + diameter * 0.5) / view.x + vec2(0.51, view.z);
        gl_Position = vec4(pos * vec2(2.0, -2.0) + vec2(-1.0, 1.0), 0.0, 1.0);
        gl_PointSize = diameter + 2.0;
        color = vec4(tint.rgb, tint.a * (1.0 + clamp(p.z * 0.009, -0.32, 0.20) * view.w));
      }
    `);
    attach(gl.FRAGMENT_SHADER, `
      precision mediump float;
      varying lowp vec4 color;
      varying mediump float diameter;
      void main() {
        vec2 offset = abs(gl_PointCoord - 0.5) * (diameter + 2.0);
        vec2 coverage = clamp(0.5 * diameter + 0.5 - offset, 0.0, min(1.0, diameter));
        gl_FragColor = vec4(color.rgb, color.a * coverage.x * coverage.y);
      }
    `);
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return null;
    gl.useProgram(program);
    gl.enable(gl.BLEND);
    gl.blendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
    const rotation = gl.getUniformLocation(program,'rotation');
    const view = gl.getUniformLocation(program,'view');
    const tint = gl.getUniformLocation(program,'tint');
    const point = gl.getAttribLocation(program,'point');
    gl.enableVertexAttribArray(point);
    const buffers = palette[0].map(() => gl.createBuffer());
    const colors = palette.map(theme => theme.map(hex =>
      new Float32Array(hex.slice(1).match(/../g).map(pair => parseInt(pair,16)/255))));
    let current;
    return (groups, theme, matrix, width, unit, center, hover) => {
      gl.viewport(0,0,width,width);
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.uniformMatrix3fv(rotation,false,matrix);
      gl.uniform4f(view,width,unit,center,hover);
      groups.forEach((g,i) => {
        gl.bindBuffer(gl.ARRAY_BUFFER,buffers[i]);
        if (current !== groups) gl.bufferData(gl.ARRAY_BUFFER,g,gl.STATIC_DRAW);
        gl.vertexAttribPointer(point,4,gl.FLOAT,false,0,0);
        gl.uniform4fv(tint,colors[theme][i]);
        gl.drawArrays(gl.POINTS,0,g.length/4);
      });
      current = groups;
    };
  }

  const gl = canvas.getContext('webgl',{ antialias:false,depth:false,powerPreference:'low-power' });
  let render = gl && gpuRenderer(gl);
  let ctx;
  function useCanvas() {
    if (gl) {
      const replacement = canvas.cloneNode(false);
      canvas.replaceWith(replacement);
      canvas = replacement;
    }
    render = null;
    ctx = canvas.getContext('2d');
  }
  if (!render) useCanvas();
  else canvas.addEventListener('webglcontextlost', () => { useCanvas(); draw(); }, {once:true});
  if (!render && !ctx) return;

  const homeYaw = -.23, homePitch = -.09;
  const clamp = (x, max) => Math.max(-max, Math.min(max,x));
  let yaw = homeYaw, pitch = homePitch, restYaw = yaw, restPitch = pitch;
  let index = 0, changing = false, frame = 0, lastTime = 0;
  let drag, moved = false, pointer, phase = 0, lift = 0;
  const matrix = new Float32Array(9);
  function draw(fast = false) {
    const theme = document.documentElement.dataset.theme === 'dark' ? 1 : 0;
    const width = canvas.width;
    const cy = Math.cos(yaw), sy = Math.sin(yaw), cx = Math.cos(pitch), sx = Math.sin(pitch);
    const roll = (index === 0 ? -.105 : -.13) + .055 * (yaw - homeYaw);
    const cr = Math.cos(roll), sr = Math.sin(roll);
    // Columns of Rz(roll) Rx(pitch) Ry(yaw), before perspective division.
    matrix.set([
      cy*cr - sy*sx*sr, cy*sr + sy*sx*cr, -sy*cx,
      -cx*sr, cx*cr, sx,
      sy*cr + cy*sx*sr, sy*sr - cy*sx*cr, cy*cx
    ]);
    const unit = width / 105 * (1 + lift * .028);
    const center = (index ? .50 : .484) - lift * (.009 + .006 * Math.sin(phase * 2));
    const groups = sample(index);
    if (render) return render(groups,theme,matrix,width,unit,center,lift);
    ctx.clearRect(0,0,width,width);
    groups.forEach((g, color) => {
      ctx.fillStyle = palette[theme][color];
      for (let i=0; i<g.length; i+=fast ? 8 : 4) {
        const x = g[i], y = g[i+1], z = g[i+2];
        const depth = matrix[2]*x + matrix[5]*y + matrix[8]*z;
        const k = unit * 230 / (230-depth);
        const r = Math.max(.83,g[i+3]*k*(fast ? 1.4 : 1));
        ctx.fillRect(width*.51 + (matrix[0]*x+matrix[3]*y+matrix[6]*z)*k,
          width*center + (matrix[1]*x+matrix[4]*y+matrix[7]*z)*k,r,r);
      }
    });
  }
  function fit() {
    const width = Math.round(model.clientWidth * Math.min(2, devicePixelRatio || 1));
    if (!width) return;
    if (canvas.width !== width) canvas.width = canvas.height = width;
    draw();
    model.querySelector('.fallback').style.display = 'none';
  }

  // Keep the last manual orientation separate from temporary hover offsets.
  function schedule() {
    if (!frame) frame = requestAnimationFrame(animate);
  }
  function animate(now) {
    frame = 0;
    if (drag) { draw(true); return; }
    const elapsed = lastTime ? now - lastTime : 16;
    // For a stationary pointer, the slow drift only needs 30 frames per second.
    const drifting = pointer && now - pointer.time > 480;
    if (lastTime && elapsed < (render && !drifting ? 15 : 31)) return schedule();
    lastTime = now;
    const dt = Math.min(elapsed,50) / 1000;
    let targetYaw = restYaw, targetPitch = restPitch;
    if (pointer) {
      phase += dt * 1.05;
      // Preserve the direction of the cursor at the extremes of the artwork.
      const sway = .38 - .26 * Math.abs(pointer.x);
      targetYaw = clamp(restYaw + .10 + pointer.x * .70 + sway * Math.sin(phase), 1.22);
      targetPitch = clamp(restPitch - pointer.y * .34 + .10 * Math.cos(phase), .78);
    }
    const follow = 1 - Math.exp(-dt * 9);
    yaw += (targetYaw - yaw) * follow;
    pitch += (targetPitch - pitch) * follow;
    lift += ((pointer ? 1 : 0) - lift) * follow;
    if (!pointer && lift < .004 && Math.abs(yaw-restYaw)+Math.abs(pitch-restPitch) < .002) {
      resetHover();
      return;
    }
    draw(true);
    schedule();
  }
  function resetHover() {
    cancelAnimationFrame(frame);
    frame = lastTime = lift = 0;
    pointer = null;
    yaw = restYaw;
    pitch = restPitch;
    draw();
  }
  function followPointer(e) {
    if (drag || e.pointerType !== 'mouse' || e.buttons || !mouse.matches || motion.matches) return;
    const box = model.getBoundingClientRect();
    if (!pointer) phase = .76;
    pointer = {
      x:clamp(2 * (e.clientX-box.left)/box.width - 1,1),
      y:clamp(2 * (e.clientY-box.top)/box.height - 1,1),
      time:performance.now()
    };
    schedule();
  }
  function leave() {
    if (!pointer) return;
    pointer = null;
    if (!drag) schedule();
  }
  function stop() {
    if (!frame && !drag && !pointer && !lift) return;
    drag = null;
    resetHover();
  }
  model.addEventListener('pointerenter',followPointer);
  model.addEventListener('pointerleave',leave);
  window.addEventListener('blur',stop);
  document.addEventListener('visibilitychange', () => { if (document.hidden) stop(); });
  motion.addEventListener('change',stop);
  mouse.addEventListener('change',stop);
  new IntersectionObserver(entries => { if (!entries[0].isIntersecting) stop(); }).observe(model);

  function select(next) {
    if (changing || index === next) return;
    const replace = () => {
      index = next;
      restYaw = homeYaw;
      restPitch = homePitch;
      if (!pointer) resetHover();
      else { draw(); schedule(); }
      document.getElementById('shape-number').textContent = '0' + (index+1);
      document.getElementById('shape-name').textContent = names[index];
      choices.forEach((b,i) => b.setAttribute('aria-pressed',i === index));
    };
    if (motion.matches || !canvas.animate) return replace();
    changing = true;
    const faded = { transform:'scale(.91) rotate(4deg)',opacity:0 };
    const shown = { transform:'scale(1)',opacity:1 };
    canvas.animate([shown,faded],130).onfinish = () => {
      replace();
      canvas.animate([faded,shown],{duration:250,easing:'ease-out'});
      changing = false;
    };
  }
  choices.forEach((b,i) => b.addEventListener('click', () => select(i)));
  model.addEventListener('pointerdown', e => {
    if (!e.isPrimary || e.button !== 0) return;
    model.setPointerCapture(e.pointerId);
    drag = {x:e.clientX,y:e.clientY,yaw,pitch,id:e.pointerId};
    moved = false;
  });
  model.addEventListener('pointermove', e => {
    if (!drag) return followPointer(e);
    if (drag.id !== e.pointerId) return;
    const dx = e.clientX-drag.x, dy = e.clientY-drag.y;
    if (!moved && Math.hypot(dx,dy)<5) return;
    moved = true;
    yaw = clamp(drag.yaw + dx * .009,1.22);
    pitch = clamp(drag.pitch - dy * .007,.78);
    schedule();
  });
  function end(e) {
    if (!drag || drag.id !== e.pointerId) return;
    drag = null;
    if (moved) {
      restYaw = yaw;
      restPitch = pitch;
      pointer = null;
    }
    if (pointer || lift) schedule();
    else resetHover();
  }
  model.addEventListener('pointerup',end);
  model.addEventListener('pointercancel',end);
  model.addEventListener('lostpointercapture',end);
  model.addEventListener('click', e => {
    if (!moved || e.detail === 0) select((index+1) % names.length);
  });
  model.addEventListener('keydown', e => {
    if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') {
      e.preventDefault();
      restYaw = clamp(restYaw + (e.key === 'ArrowRight' ? .16 : -.16),1.22);
      resetHover();
    }
  });
  fit();
  new ResizeObserver(fit).observe(model);
  new MutationObserver(() => draw()).observe(document.documentElement,{attributes:true, attributeFilter:['data-theme']});
})();
