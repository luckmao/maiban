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
  // Every shape shares the same flight paths. Its points meet in a swirling
  // cloud halfway through a change, so no frame needs to fade to empty.
  const count = 65430, sides = 15500, dust = 730;
  const streams = new Float32Array(count * 4);
  let seed = 7043;
  const noise = () => ((seed = Math.imul(1664525,seed) + 1013904223 >>> 0) / 4294967296);
  for (let i=0; i<streams.length; i+=4) {
    const angle = noise() * Math.PI * 2;
    const z = noise() * 2 - 1;
    const radius = Math.cbrt(noise());
    const planar = Math.sqrt(1-z*z) * radius;
    streams[i] = Math.cos(angle) * planar;
    streams[i+1] = Math.sin(angle) * planar;
    streams[i+2] = z * radius;
    streams[i+3] = noise();
  }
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
    const details = index === 0 ? 7600 : 10200;
    for (let n = 0; n < count - details - sides - dust;) {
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
    for (let n = 0; n < sides; n++) {
      const [x,y] = xy(edges[Math.floor(random()*edges.length)]);
      const f = random();
      dot(f < .07 || f > .92 ? 5 : (x + y * .6 > 0 ? 4 : 2),x,y,4 - 12*f,.1 + random()*.14);
    }
    // The smile, eyes and other details sit slightly above the face.
    for (let n = 0; n < details; n++) {
      const i = marks[Math.floor(random()*marks.length)];
      const [x,y] = xy(i);
      const z = front(x,y,dist[i]/scale);
      dot(random() > .34 ? 6 : 7,x,y,z+random()*1.6,.15+random()*.17);
    }
    for (let n = 0; n < dust; n++) {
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
      attribute vec4 stream;
      uniform mat3 rotation;
      uniform vec4 view;
      uniform vec4 tint;
      uniform vec3 brush;
      uniform vec4 wave;
      uniform vec3 flight;
      uniform vec3 glow;
      uniform float mobility;
      varying lowp vec4 color;
      varying mediump float diameter;
      void main() {
        float mixIn = smoothstep(0.18 * stream.w, 1.0, flight.x);
        vec3 local = point.xyz;
        if (mixIn > 0.0) {
          float band = floor(stream.w * 3.0) - 1.0;
          float swirl = stream.x * 4.7 + flight.y + band * 2.1;
          float a = flight.y + stream.z * 0.38 + stream.x * 0.6;
          vec2 flow = vec2(stream.x * 56.0 + 3.5 * sin(2.0 * swirl),
            stream.y * (8.0 + stream.w * 8.0) + 14.0 * sin(swirl) + band * 15.0);
          flow = mat2(cos(a),sin(a),-sin(a),cos(a)) * flow;
          vec3 cloud = vec3(flow, 33.0 * stream.z + 10.0 * cos(swirl));
          local = mix(local, cloud, mixIn) + point.xyz * mixIn * (1.0 - mixIn);
        }
        vec3 p = rotation * local;
        float k = view.y * 230.0 / (230.0 - p.z);
        vec2 pos = p.xy * k / view.x + vec2(0.51, view.z);
        // Work in projected space so the wake stays under the cursor at
        // every orientation. The depth of each particle changes its reach.
        vec2 delta = pos - brush.xy;
        float d = length(delta);
        float pull = (1.0 - smoothstep(0.0, 0.215, d)) * brush.z;
        vec2 ray = pos - wave.xy;
        float r = length(ray);
        float ripple = (1.0 - smoothstep(0.0, 0.165, abs(r - wave.z))) * wave.w;
        float spark = (pull + ripple) * (1.0 - mixIn) * (0.25 + stream.w * 1.4) * mobility;
        float strength = (1.0 - mixIn) * (1.0 + stream.z * 0.42) * mobility;
        pos += strength * (delta * (0.083 * pull / (0.017 + d)) +
                           ray * (0.052 * ripple / (0.021 + r)));
        pos += stream.xy * spark * 0.094 * mobility;
        diameter = max(0.83, mix(point.w, 0.12 + 0.12 * stream.w, mixIn) * k);
        diameter *= 1.0 + min(spark, 1.0) * 0.18;
        pos += diameter * 0.5 / view.x;
        gl_Position = vec4((pos - 0.5) * vec2(2.0,-2.0) * flight.z, 0.0, 1.0);
        gl_PointSize = diameter + 2.0;
        vec3 rgb = mix(tint.rgb, glow, min(0.96, spark * 0.85 + mixIn * 0.96));
        float alpha = mix(tint.a, 0.16 + stream.w * 0.36, mixIn);
        color = vec4(rgb, alpha * (1.0 + clamp(p.z * 0.009, -0.32, 0.20) * view.w));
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
    const brush = gl.getUniformLocation(program,'brush');
    const wave = gl.getUniformLocation(program,'wave');
    const flight = gl.getUniformLocation(program,'flight');
    const glow = gl.getUniformLocation(program,'glow');
    const mobility = gl.getUniformLocation(program,'mobility');
    const stream = gl.getAttribLocation(program,'stream');
    const paths = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER,paths);
    gl.bufferData(gl.ARRAY_BUFFER,streams,gl.STATIC_DRAW);
    gl.enableVertexAttribArray(stream);
    const point = gl.getAttribLocation(program,'point');
    gl.enableVertexAttribArray(point);
    const buffers = palette[0].map(() => gl.createBuffer());
    const colors = palette.map(theme => theme.map(hex =>
      new Float32Array(hex.slice(1).match(/../g).map(pair => parseInt(pair,16)/255))));
    let current;
    return (groups, theme, matrix, width, unit, center, hover) => {
      gl.viewport(0,0,canvas.width,canvas.height);
      gl.clear(gl.COLOR_BUFFER_BIT);
      gl.uniformMatrix3fv(rotation,false,matrix);
      gl.uniform4f(view,width,unit,center,hover);
      gl.uniform3fv(brush,cursor);
      gl.uniform4fv(wave,ring);
      gl.uniform3f(flight,spread,twist,width/canvas.width);
      if (theme) gl.uniform3f(glow,.43,.85,1);
      else gl.uniform3f(glow,.12,.25,1);
      let offset = 0;
      groups.forEach((g,i) => {
        gl.bindBuffer(gl.ARRAY_BUFFER,paths);
        gl.vertexAttribPointer(stream,4,gl.FLOAT,false,0,offset);
        offset += g.byteLength;
        gl.bindBuffer(gl.ARRAY_BUFFER,buffers[i]);
        if (current !== groups) gl.bufferData(gl.ARRAY_BUFFER,g,gl.STATIC_DRAW);
        gl.vertexAttribPointer(point,4,gl.FLOAT,false,0,0);
        gl.uniform4fv(tint,colors[theme][i]);
        gl.uniform1f(mobility,flex(i));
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
  let index = 0, selected = 0, frame = 0, lastTime = 0;
  const flightMs = 1060, peak = .42;
  let launch = null, spread = 0, twist = 0;
  let drag, moved = false, pointer, phase = 0, lift = 0;
  const cursor = new Float32Array(3);
  const ring = new Float32Array(4);
  let impulse = 0, rippleTime = 0, ripplePower = 0;
  const matrix = new Float32Array(9);
  const smooth = t => t <= 0 ? 0 : t >= 1 ? 1 : t*t*(3-2*t);
  // Keep the face, lightning bolt and menu symbols legible under the ripple.
  const flex = color => color >= 6 ? .5 : 1;
  function draw(fast = false) {
    const theme = document.documentElement.dataset.theme === 'dark' ? 1 : 0;
    const width = modelPixels;
    const cy = Math.cos(yaw), sy = Math.sin(yaw), cx = Math.cos(pitch), sx = Math.sin(pitch);
    const roll = -.13 + (index ? 0 : .025 * (1-spread)) + .055 * (yaw - homeYaw);
    const cr = Math.cos(roll), sr = Math.sin(roll);
    // Columns of Rz(roll) Rx(pitch) Ry(yaw), before perspective division.
    matrix.set([
      cy*cr - sy*sx*sr, cy*sr + sy*sx*cr, -sy*cx,
      -cx*sr, cx*cr, sx,
      sy*cr + cy*sx*sr, sy*sr - cy*sx*cr, cy*cx
    ]);
    const unit = width / 105 * (1 + lift * .028);
    const center = .50 - (index ? 0 : .016 * (1-spread)) - lift * (.009 + .006 * Math.sin(phase * 2));
    const groups = sample(index);
    if (render) return render(groups,theme,matrix,width,unit,center,lift);
    ctx.clearRect(0,0,canvas.width,canvas.height);
    const pad = (canvas.width-width)*.5;
    let offset = 0;
    groups.forEach((g, color) => {
      ctx.fillStyle = palette[theme][color];
      const mobility = flex(color);
      for (let i=0; i<g.length; i+=fast ? 8 : 4) {
        let x = g[i], y = g[i+1], z = g[i+2], radius = g[i+3];
        const j = offset+i, u = streams[j], v = streams[j+1], w = streams[j+2];
        const delay = streams[j+3]*.18;
        const blend = smooth((spread-delay)/(1-delay));
        if (blend) {
          const band = Math.floor(streams[j+3]*3)-1;
          const swirl = u*4.7+twist+band*2.1;
          const a = twist+w*.38+u*.6, c = Math.cos(a), s = Math.sin(a);
          const dx = 56*u+3.5*Math.sin(2*swirl);
          const dy = v*(8+streams[j+3]*8)+14*Math.sin(swirl)+band*15;
          x = x*(1-blend*blend) + (dx*c-dy*s)*blend;
          y = y*(1-blend*blend) + (dx*s+dy*c)*blend;
          z = z*(1-blend*blend) + (33*w+10*Math.cos(swirl))*blend;
          radius += (.12+.12*streams[j+3]-radius)*blend;
        }
        const depth = matrix[2]*x + matrix[5]*y + matrix[8]*z;
        const k = unit * 230 / (230-depth);
        const r = Math.max(.83,radius*k*(fast ? 1.4 : 1));
        let px = .51 + (matrix[0]*x+matrix[3]*y+matrix[6]*z)*k/width;
        let py = center + (matrix[1]*x+matrix[4]*y+matrix[7]*z)*k/width;
        if (cursor[2] || ring[3]) {
          const dx = px-cursor[0], dy = py-cursor[1], d = Math.sqrt(dx*dx+dy*dy);
          const rx = px-ring[0], ry = py-ring[1], rd = Math.sqrt(rx*rx+ry*ry);
          const push = (1-smooth(d/.215))*cursor[2];
          const ripple = (1-smooth(Math.abs(rd-ring[2])/.165))*ring[3];
          const scatter = (push+ripple)*(.25+streams[j+3]*1.4)*.094*mobility;
          const f = (1+.42*w)*.083*push/(d+.017), t = (1+.42*w)*.052*ripple/(rd+.021);
          px += (1-blend)*mobility*(dx*f+rx*t+u*scatter);
          py += (1-blend)*mobility*(dy*f+ry*t+v*scatter);
        }
        ctx.fillRect(pad+width*px,pad+width*py,r,r);
      }
      offset += g.length;
    });
  }
  let modelPixels = 0;
  function fit() {
    const ratio = Math.min(2, devicePixelRatio || 1);
    modelPixels = Math.round(model.clientWidth * ratio);
    const width = Math.round(canvas.clientWidth * ratio);
    if (!width || !modelPixels) return;
    if (canvas.width !== width) canvas.width = canvas.height = width;
    draw();
    model.querySelector('.fallback').style.display = 'none';
  }

  // Keep the last manual orientation separate from temporary hover offsets.
  function schedule() {
    if (!frame) frame = requestAnimationFrame(animate);
  }
  function updateScatter(now,dt) {
    impulse *= Math.exp(-dt*4.25);
    if (pointer) {
      const response = 1-Math.exp(-dt*24);
      cursor[0] += ((pointer.x+1)*.5-cursor[0])*response;
      cursor[1] += ((pointer.y+1)*.5-cursor[1])*response;
    }
    cursor[2] = lift * (.16 + .93*impulse);
    const age = Math.max(0,(now-rippleTime)/980);
    ring[2] = age * .94;
    ring[3] = ripplePower * lift * (1-smooth((age-.2)/.8));
    if (launch === null) return;
    // The middle frame is independent of the source and target silhouettes.
    const t = Math.max(0,(now-launch)/flightMs);
    spread = t < peak ? t/peak : Math.max(0,(1-t)/(1-peak));
    twist += dt*2.45;
    if (t >= peak) index = selected;
    if (t >= 1) launch = null;
  }
  function animate(now) {
    frame = 0;
    if (drag && launch === null) { draw(true); return; }
    const elapsed = lastTime ? now - lastTime : 16;
    // For a stationary pointer, the slow drift only needs 30 frames per second.
    const drifting = pointer && now - pointer.time > 480 && launch === null;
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
    if (!drag) {
      yaw += (targetYaw - yaw) * follow;
      pitch += (targetPitch - pitch) * follow;
    }
    lift += ((pointer ? 1 : 0) - lift) * follow;
    updateScatter(now,dt);
    if (!pointer && !drag && launch === null && lift < .004 && Math.abs(yaw-restYaw)+Math.abs(pitch-restPitch) < .002) {
      resetHover();
      return;
    }
    draw(true);
    schedule();
  }
  function resetHover() {
    cancelAnimationFrame(frame);
    frame = lastTime = lift = 0;
    index = selected;
    launch = null;
    impulse = ripplePower = spread = cursor[2] = ring[3] = 0;
    pointer = null;
    yaw = restYaw;
    pitch = restPitch;
    draw();
  }
  function followPointer(e) {
    if (drag || e.pointerType !== 'mouse' || e.buttons || !mouse.matches || motion.matches) return;
    const box = model.getBoundingClientRect();
    const x = clamp(2 * (e.clientX-box.left)/box.width - 1,1);
    const y = clamp(2 * (e.clientY-box.top)/box.height - 1,1);
    const time = performance.now();
    if (!pointer) {
      phase = .76;
      cursor[0] = (x+1)*.5;
      cursor[1] = (y+1)*.5;
      impulse = 1;
    } else {
      const speed = Math.hypot(x-pointer.x,y-pointer.y)/Math.max(8,time-pointer.time);
      impulse = Math.max(impulse, Math.min(1, speed*270));
    }
    // A broad wave on entry, then softer ones only after substantial movement.
    if (!pointer || (time-rippleTime > 580 && Math.hypot(x+1-2*ring[0],y+1-2*ring[1]) > .45)) {
      rippleTime = time;
      ripplePower = pointer ? .46 : 1;
      ring[0] = (x+1)*.5;
      ring[1] = (y+1)*.5;
    }
    pointer = {x,y,time};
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
    if (selected === next) return;
    selected = next;
    restYaw = homeYaw;
    restPitch = homePitch;
    document.getElementById('shape-number').textContent = '0' + (next+1);
    document.getElementById('shape-name').textContent = names[next];
    choices.forEach((b,i) => b.setAttribute('aria-pressed',i === next));
    if (motion.matches) return resetHover();
    sample(next);
    // A second click can redirect a cloud in flight without restarting its spin.
    if (launch === null) twist = -1.1;
    launch = performance.now() - spread*flightMs*peak;
    schedule();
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
    if (pointer || lift || launch !== null) schedule();
    else resetHover();
  }
  model.addEventListener('pointerup',end);
  model.addEventListener('pointercancel',end);
  model.addEventListener('lostpointercapture',end);
  model.addEventListener('click', e => {
    if (!moved || e.detail === 0) select((selected+1) % names.length);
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
