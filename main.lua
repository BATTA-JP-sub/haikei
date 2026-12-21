-- 設定：スプライトシートの分割数とFPS
local COLS = 4        -- 横のコマ数
local ROWS = 4        -- 縦のコマ数
local TOTAL_FRAMES = 16
local VIDEO_FPS = 12  -- 映像の再生速度

-- 状態管理
local isPlaying = false
local startTime = 0
local originX, originY, originZ = 0, 0, 0
local mapSize = 128   -- 地図（倍率1）と同じ128x128ブロック範囲

-- WebGL用変数
local prog, vbo, glTex
local uMvpLoc, uUvOffsetLoc, uUvScaleLoc, uTexLoc

-- PNG画像の読み込み（起動時に1回だけ行う）
local img = textures.load("frame/frames_1.png")

-- スタート用コマンドの登録（例: /playground [サイズ]）
commands.register("playground", function(args)
    if not player.exists() then return end

    -- コマンド引数でサイズ変更可能（省略時は地図と同じ128）
    mapSize = tonumber(args[1]) or 128

    -- プレイヤーの現在ブロック座標を基準点（北西角）に設定
    local px, py, pz = player.blockPos()
    originX = px
    originY = py + 0.02 -- 地面のブロックと重なってチラつく（Zファイティング）のを防ぐ
    originZ = pz

    startTime = timer.time()
    isPlaying = true
    chat.print("地面映像をスタートしました (" .. mapSize .. "x" .. mapSize .. " 範囲)")
end, "地面にPNG映像を再生します")

-- 停止用コマンド
commands.register("stopground", function()
    isPlaying = false
    chat.print("地面映像を停止しました")
end, "地面映像を停止します")

-- WebGLシェーダーとバッファの初期化（初回描画時に1回だけ実行）
local function initGL()
    local vs = [[#version 300 es
        in vec3 aPos;
        in vec2 aUv;
        uniform mat4 uMvp;
        uniform vec2 uUvOffset;
        uniform vec2 uUvScale;
        out vec2 vUv;
        void main() {
            gl_Position = uMvp * vec4(aPos, 1.0);
            vUv = aUv * uUvScale + uUvOffset;
        }
    ]]

    local fs = [[#version 300 es
        precision mediump float;
        in vec2 vUv;
        uniform sampler2D uTex;
        out vec4 fragColor;
        void main() {
            fragColor = texture(uTex, vUv);
        }
    ]]

    prog = gl.program(vs, fs)
    uMvpLoc = gl.getUniformLocation(prog, "uMvp")
    uUvOffsetLoc = gl.getUniformLocation(prog, "uUvOffset")
    uUvScaleLoc = gl.getUniformLocation(prog, "uUvScale")
    uTexLoc = gl.getUniformLocation(prog, "uTex")

    -- 頂点バッファ（位置3 + UV2 = 5要素 × 6頂点）
    vbo = gl.createBuffer()

    -- ZeusのtextureオブジェクトからWebGLテクスチャを取得・設定
    -- ※環境により gl.createTexture で転送が必要な場合は img のデータを利用
    glTex = img.glId or img.id
end

-- 3Dワールド描画イベント（毎フレーム実行）
on("render_world", function(view)
    if not isPlaying or not img then return end
    if not prog then initGL() end

    -- 経過時間から現在のフレーム番号を計算
    local elapsed = timer.time() - startTime
    local frame = math.floor(elapsed * VIDEO_FPS) % TOTAL_FRAMES
    local col = frame % COLS
    local row = math.floor(frame / COLS)

    local scaleU = 1.0 / COLS
    local scaleV = 1.0 / ROWS
    local offsetU = col * scaleU
    local offsetV = row * scaleV

    -- カメラ相対座標の計算（render_worldの必須ルール）
    local x0 = originX - view.x
    local y0 = originY - view.y
    local z0 = originZ - view.z
    local x1 = x0 + mapSize
    local z1 = z0 + mapSize

    -- 地面に平行な四角形（2つの三角形）の頂点データ
    local vertices = gl.f32{
        x0, y0, z0,  0.0, 0.0,
        x0, y0, z1,  0.0, 1.0,
        x1, y0, z1,  1.0, 1.0,

        x0, y0, z0,  0.0, 0.0,
        x1, y0, z1,  1.0, 1.0,
        x1, y0, z0,  1.0, 0.0
    }

    gl.useProgram(prog)

    -- 深度テストを有効化（ブロックの後ろに隠れるようにする）
    gl.enable(gl.DEPTH_TEST)
    gl.depthFunc(view.depthFunc)

    -- 透過PNG対応
    gl.enable(gl.BLEND)
    gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA)

    -- 行列とUVアニメーションの送信
    local mvp = matrix.multiply(view.projection, view.view)
    gl.uniformMatrix4fv(uMvpLoc, false, mvp)
    gl.uniform2f(uUvOffsetLoc, offsetU, offsetV)
    gl.uniform2f(uUvScaleLoc, scaleU, scaleV)

    -- テクスチャのバインド
    if glTex then
        gl.activeTexture(gl.TEXTURE0)
        gl.bindTexture(gl.TEXTURE_2D, glTex)
        gl.uniform1i(uTexLoc, 0)
    end

    -- 描画実行
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo)
    gl.bufferData(gl.ARRAY_BUFFER, vertices, gl.DYNAMIC_DRAW)

    local stride = 5 * 4 -- float(4byte) * 5
    gl.enableVertexAttribArray(0)
    gl.vertexAttribPointer(0, 3, gl.FLOAT, false, stride, 0)
    gl.enableVertexAttribArray(1)
    gl.vertexAttribPointer(1, 2, gl.FLOAT, false, stride, 3 * 4)

    gl.drawArrays(gl.TRIANGLES, 0, 6)
end)
