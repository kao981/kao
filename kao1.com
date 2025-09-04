<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Basketball Shooter</title>
    <script src="https://cdn.tailwindcss.com"></script>
    <style>
        @import url('https://fonts.googleapis.com/css2?family=Inter:wght@400;700&display=swap');
        body {
            font-family: 'Inter', sans-serif;
            background-color: #f0f4f8;
            display: flex;
            justify-content: center;
            align-items: center;
            height: 100vh;
            margin: 0;
            overflow: hidden;
        }
        canvas {
            background-color: #fff;
            border-radius: 1rem;
            box-shadow: 0 10px 15px -3px rgba(0, 0, 0, 0.1), 0 4px 6px -2px rgba(0, 0, 0, 0.05);
            touch-action: none; /* Prevents default touch actions */
        }
        #game-container {
            display: flex;
            flex-direction: column;
            align-items: center;
            gap: 1rem;
            padding: 1rem;
        }
        #ui-container {
            display: flex;
            justify-content: space-between;
            width: 100%;
            max-width: 800px;
            padding: 0 1rem;
        }
        #status-bar {
            background-color: #1e293b;
            color: #f8fafc;
            padding: 0.5rem 1rem;
            border-radius: 9999px;
            font-size: 1.25rem;
            font-weight: bold;
            text-align: center;
            min-width: 150px;
        }
        #instructions {
            background-color: #f1f5f9;
            color: #475569;
            padding: 1rem;
            border-radius: 0.75rem;
            text-align: center;
            font-size: 0.875rem;
            max-width: 400px;
            box-shadow: 0 4px 6px -1px rgba(0, 0, 0, 0.1), 0 2px 4px -1px rgba(0, 0, 0, 0.06);
        }
    </style>
</head>
<body>
    <div id="game-container">
        <div id="ui-container">
            <div id="status-bar" class="bg-blue-600">คะแนน: <span id="score-display">0</span></div>
            <div id="status-bar" class="bg-red-600">เวลา: <span id="time-display">0</span></div>
        </div>
        <canvas id="gameCanvas"></canvas>
        <div id="instructions">
            <p><strong>วิธีการเล่น:</strong></p>
            <p>คลิกและลากเมาส์ หรือแตะค้างและลากนิ้วเพื่อกำหนดทิศทางและความแรงในการยิงลูกบาสเกตบอล</p>
            <p>ปล่อยเพื่อยิง!</p>
        </div>
    </div>

    <script>
        const canvas = document.getElementById('gameCanvas');
        const ctx = canvas.getContext('2d');
        const scoreDisplay = document.getElementById('score-display');
        const timeDisplay = document.getElementById('time-display');

        // Game state
        let score = 0;
        let gameTime = 60; // 60 seconds
        let isGameRunning = false;
        let lastTimestamp = 0;
        let gameLoopInterval;

        // Ball properties
        const ball = {
            x: 0,
            y: 0,
            radius: 15,
            vx: 0,
            vy: 0,
            color: '#FF6F00',
            isShooting: false,
            gravity: 0.3
        };

        // Hoop properties
        const hoop = {
            x: 0,
            y: 0,
            width: 100,
            height: 10,
            color: '#8B4513',
            rimColor: '#000',
            rimWidth: 5,
            backboardColor: '#6B4A3A',
            netColor: '#f1f5f9'
        };

        const backboard = {
            x: 0,
            y: 0,
            width: 10,
            height: 50,
            color: '#ccc'
        };

        // Drag and shoot
        let isDragging = false;
        let startX, startY;

        // Resize canvas to fit the screen
        function resizeCanvas() {
            canvas.width = Math.min(window.innerWidth - 40, 800);
            canvas.height = Math.min(window.innerHeight - 200, 500);
            hoop.x = canvas.width - 150;
            hoop.y = canvas.height - 250;
            backboard.x = hoop.x + hoop.width - backboard.width;
            backboard.y = hoop.y - backboard.height + 5;
            ball.x = canvas.width / 4;
            ball.y = canvas.height - 50;
        }

        window.addEventListener('resize', resizeCanvas);
        window.onload = function () {
            resizeCanvas();
            startGame();
        };

        // Event listeners for mouse and touch
        canvas.addEventListener('mousedown', handleStart);
        canvas.addEventListener('mousemove', handleMove);
        canvas.addEventListener('mouseup', handleEnd);
        canvas.addEventListener('touchstart', handleStart);
        canvas.addEventListener('touchmove', handleMove);
        canvas.addEventListener('touchend', handleEnd);

        function handleStart(e) {
            e.preventDefault();
            if (ball.isShooting || !isGameRunning) return;
            isDragging = true;
            const pos = getMousePos(canvas, e);
            startX = pos.x;
            startY = pos.y;
        }

        function handleMove(e) {
            e.preventDefault();
            if (!isDragging || ball.isShooting) return;
            const pos = getMousePos(canvas, e);
            draw();
            ctx.beginPath();
            ctx.moveTo(ball.x, ball.y);
            ctx.lineTo(pos.x, pos.y);
            ctx.lineWidth = 2;
            ctx.strokeStyle = '#374151';
            ctx.stroke();
            ctx.closePath();
        }

        function handleEnd(e) {
            e.preventDefault();
            if (!isDragging || ball.isShooting) return;
            isDragging = false;
            const pos = getMousePos(canvas, e);
            const dx = startX - pos.x;
            const dy = startY - pos.y;
            ball.vx = dx / 15;
            ball.vy = dy / 15;
            ball.isShooting = true;
        }

        function getMousePos(canvas, event) {
            const rect = canvas.getBoundingClientRect();
            let x, y;
            if (event.touches) {
                x = event.touches[0].clientX - rect.left;
                y = event.touches[0].clientY - rect.top;
            } else {
                x = event.clientX - rect.left;
                y = event.clientY - rect.top;
            }
            return { x, y };
        }

        function drawBall() {
            ctx.beginPath();
            ctx.arc(ball.x, ball.y, ball.radius, 0, Math.PI * 2);
            ctx.fillStyle = ball.color;
            ctx.fill();
            ctx.closePath();
        }

        function drawHoop() {
            // Backboard
            ctx.fillStyle = backboard.color;
            ctx.fillRect(backboard.x, backboard.y, backboard.width, backboard.height);

            // Hoop
            ctx.fillStyle = hoop.color;
            ctx.fillRect(hoop.x, hoop.y, hoop.width, hoop.height);

            // Rim
            ctx.fillStyle = hoop.rimColor;
            ctx.fillRect(hoop.x, hoop.y, hoop.width, hoop.rimWidth);
            ctx.fillRect(hoop.x, hoop.y, hoop.rimWidth, hoop.height);

            // Net
            ctx.strokeStyle = hoop.netColor;
            ctx.lineWidth = 2;
            ctx.beginPath();
            ctx.moveTo(hoop.x, hoop.y + hoop.height);
            ctx.lineTo(hoop.x + hoop.width / 2, hoop.y + 50);
            ctx.lineTo(hoop.x + hoop.width, hoop.y + hoop.height);
            ctx.stroke();
            ctx.closePath();
        }

        function update() {
            if (!isGameRunning) return;

            // Update ball position
            if (ball.isShooting) {
                ball.x += ball.vx;
                ball.y -= ball.vy;
                ball.vy -= ball.gravity;
            }

            // Check for collision with walls
            if (ball.x + ball.radius > canvas.width || ball.x - ball.radius < 0) {
                ball.vx *= -0.7; // Bounce off with some energy loss
            }
            if (ball.y - ball.radius < 0) {
                ball.vy *= -0.7;
            }
            
            // Check for scoring
            if (ball.x > hoop.x && ball.x < hoop.x + hoop.width &&
                ball.y > hoop.y - ball.radius && ball.y < hoop.y + hoop.height) {
                
                if (!ball.hasScored) {
                    score++;
                    scoreDisplay.textContent = score;
                    ball.hasScored = true;
                }
            }

            // Reset ball if it goes off screen
            if (ball.y > canvas.height + ball.radius) {
                resetBall();
            }

            // Check for collision with backboard
            if (ball.x + ball.radius > backboard.x && ball.x - ball.radius < backboard.x + backboard.width &&
                ball.y + ball.radius > backboard.y && ball.y - ball.radius < backboard.y + backboard.height) {
                ball.vx *= -0.7; // Bounce off
            }
        }

        function resetBall() {
            ball.x = canvas.width / 4;
            ball.y = canvas.height - 50;
            ball.vx = 0;
            ball.vy = 0;
            ball.isShooting = false;
            ball.hasScored = false;
        }

        function draw() {
            ctx.clearRect(0, 0, canvas.width, canvas.height);
            drawHoop();
            drawBall();
        }

        function gameLoop(timestamp) {
            const deltaTime = (timestamp - lastTimestamp) / 1000;
            lastTimestamp = timestamp;

            if (isGameRunning) {
                update();
                draw();
                requestAnimationFrame(gameLoop);
            }
        }

        function startGame() {
            score = 0;
            scoreDisplay.textContent = score;
            gameTime = 60;
            isGameRunning = true;
            resetBall();
            draw();
            gameLoopInterval = setInterval(() => {
                gameTime--;
                timeDisplay.textContent = gameTime;
                if (gameTime <= 0) {
                    endGame();
                }
            }, 1000);
            requestAnimationFrame(gameLoop);
        }

        function endGame() {
            isGameRunning = false;
            clearInterval(gameLoopInterval);
            const finalScore = score;
            // Use a simple alert-like message box instead of alert()
            const messageBox = document.createElement('div');
            messageBox.className = 'fixed inset-0 flex items-center justify-center bg-gray-900 bg-opacity-75 z-50';
            messageBox.innerHTML = `
                <div class="bg-white p-8 rounded-lg text-center shadow-lg">
                    <h2 class="text-2xl font-bold text-gray-800 mb-4">จบเกมแล้ว!</h2>
                    <p class="text-xl text-gray-600 mb-6">คะแนนสุดท้ายของคุณคือ: <span class="text-green-600 font-extrabold text-2xl">${finalScore}</span></p>
                    <button id="restart-button" class="bg-blue-600 text-white px-6 py-2 rounded-full font-bold shadow hover:bg-blue-700 transition duration-300">เริ่มใหม่</button>
                </div>
            `;
            document.body.appendChild(messageBox);
            document.getElementById('restart-button').addEventListener('click', () => {
                document.body.removeChild(messageBox);
                startGame();
            });
        }
    </script>
</body>
</html>
