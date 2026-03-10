export default {
    async fetch(request, env, ctx) {
        const url = new URL(request.url);

        // Serve WeChat QR
        if (url.pathname === '/assets/wechat_qr.jpg') {
            const object = await env.BUCKET.get('wechat_qr.jpg');
            if (object === null) {
                return new Response('Object Not Found', { status: 404 });
            }
            const headers = new Headers();
            object.writeHttpMetadata(headers);
            headers.set('etag', object.httpEtag);
            headers.set('content-type', 'image/jpeg');
            return new Response(object.body, { headers });
        }

        // Serve macOS download
        if (url.pathname === '/download/macos') {
            const object = await env.BUCKET.get('visaif.zip');
            if (object === null) {
                return new Response('Object Not Found', { status: 404 });
            }
            const headers = new Headers();
            object.writeHttpMetadata(headers);
            headers.set('etag', object.httpEtag);
            headers.set('Content-Disposition', 'attachment; filename="visaif.zip"');
            return new Response(object.body, { headers });
        }

        // Serve Windows download
        if (url.pathname === '/download/windows') {
            const object = await env.BUCKET.get('visaif-windows.zip');
            if (object === null) {
                return new Response('Object Not Found', { status: 404 });
            }
            const headers = new Headers();
            object.writeHttpMetadata(headers);
            headers.set('etag', object.httpEtag);
            headers.set('Content-Disposition', 'attachment; filename="visaif-windows.zip"');
            return new Response(object.body, { headers });
        }

        // Serve Linux download
        if (url.pathname === '/download/linux') {
            const object = await env.BUCKET.get('visaif-linux.zip');
            if (object === null) {
                return new Response('Object Not Found', { status: 404 });
            }
            const headers = new Headers();
            object.writeHttpMetadata(headers);
            headers.set('etag', object.httpEtag);
            headers.set('Content-Disposition', 'attachment; filename="visaif-linux.zip"');
            return new Response(object.body, { headers });
        }

        // Serve Android APK
        if (url.pathname === '/download/android') {
            const object = await env.BUCKET.get('visaif-android.apk');
            if (object === null) {
                return new Response('Object Not Found', { status: 404 });
            }
            const headers = new Headers();
            object.writeHttpMetadata(headers);
            headers.set('etag', object.httpEtag);
            headers.set('Content-Disposition', 'attachment; filename="visaif-android.apk"');
            return new Response(object.body, { headers });
        }

        // Serve Android APK Hash
        if (url.pathname === '/download/android/hash') {
            const object = await env.BUCKET.get('visaif-android.apk.sha256');
            if (object === null) {
                return new Response('Object Not Found', { status: 404 });
            }
            return new Response(object.body, {
                headers: { 'content-type': 'text/plain;charset=UTF-8' },
            });
        }

        // Serve Privacy Policy
        if (url.pathname === '/privacy') {
            const html = `<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Privacy Policy - Visaif</title>
    <link rel="stylesheet" href="/style.css">
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Outfit:wght@300;400;600;700&display=swap" rel="stylesheet">
</head>
<body>
    <nav>
        <div class="container">
            <div class="logo">
                <a href="/" style="text-decoration: none; color: white;"><span class="logo-text">Visaif</span></a>
            </div>
            <div class="nav-links">
                <a href="/#features">Features</a>
                <a href="/#download" class="btn-primary">Download</a>
            </div>
        </div>
    </nav>

    <main class="container" style="padding-top: 10rem; padding-bottom: 5rem; max-width: 800px;">
        <h1 class="gradient-text" style="font-size: 3rem; margin-bottom: 2rem;">Privacy Policy</h1>
        
        <section style="background: var(--glass); border: 1px solid var(--glass-border); border-radius: 24px; padding: 3rem; margin-bottom: 2rem;">
            <p style="font-size: 1.1rem; margin-bottom: 1.5rem; color: var(--text-light);">
                At Visaif, we take your privacy seriously. This policy describes how we handle information in our mobile and desktop applications.
            </p>

            <h2 style="font-size: 1.8rem; margin-bottom: 1rem; color: var(--text-light);">No Personal Data Collection</h2>
            <p style="color: var(--text-muted); margin-bottom: 1.5rem;">
                <strong>Visaif does NOT collect, store, or transmit your personal information to our servers.</strong> 
                All passport details, photos, and MRZ data processed by the app remain strictly on your local device. 
                We do not have access to your documents, and we never will.
            </p>

            <h2 style="font-size: 1.8rem; margin-bottom: 1rem; color: var(--text-light);">Local Processing Only</h2>
            <p style="color: var(--text-muted); margin-bottom: 1.5rem;">
                The MRZ (Machine Readable Zone) recognition and OCR (Optical Character Recognition) features perform all computations locally. 
                No images or extracted data are uploaded to the cloud for processing.
            </p>

            <h2 style="font-size: 1.8rem; margin-bottom: 1rem; color: var(--text-light);">Third-Party Services</h2>
            <p style="color: var(--text-muted); margin-bottom: 1.5rem;">
                The application includes a built-in browser to help you navigate official government websites. 
                When you use this browser, you are interacting directly with those third-party websites. 
                Visaif provides autofill capabilities for your convenience, but the data is only filled at your explicit request. 
                Please refer to the privacy policies of the government websites you visit.
            </p>

            <h2 style="font-size: 1.8rem; margin-bottom: 1rem; color: var(--text-light);">Updates</h2>
            <p style="color: var(--text-muted);">
                We may update this policy periodically to reflect changes in our practices. 
                The latest version will always be available on this page.
            </p>
        </section>

        <p style="text-align: center; color: var(--text-muted);">Last Updated: March 2026</p>
    </main>

    <footer>
        <div class="container">
            <div class="footer-content">
                <div class="footer-logo">Visaif</div>
                <p>&copy; 2026 Visaif. All rights reserved.</p>
                <div class="social-links">
                    <a href="/">Home</a>
                    <a href="/#download">Download</a>
                </div>
            </div>
        </div>
    </footer>
</body>
</html>`;
            return new Response(html, {
                headers: { 'content-type': 'text/html;charset=UTF-8' },
            });
        }

        // Serve HTML
        if (url.pathname === '/' || url.pathname === '/index.html') {
            const html = `<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Visaif - Travel Seamlessly</title>
    <meta name="description" content="Visaif is your ultimate travel companion, helping you navigate visa requirements and travel documents with ease. Download now on all platforms.">
    <link rel="stylesheet" href="/style.css">
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Outfit:wght@300;400;600;700&display=swap" rel="stylesheet">
</head>
<body>
    <div class="background-blobs">
        <div class="blob blob-1"></div>
        <div class="blob blob-2"></div>
        <div class="blob blob-3"></div>
    </div>
    
    <nav>
        <div class="container">
            <div class="logo">
                <span class="logo-text">Visaif</span>
            </div>
            <div class="nav-links">
                <a href="#features">Features</a>
                <a href="#download" class="btn-primary">Download</a>
            </div>
        </div>
    </nav>

    <header class="hero">
        <div class="container">
            <div class="hero-content">
                <h1 class="fade-in">Travel the World <br><span class="gradient-text">Without Boundaries</span></h1>
                <p class="fade-in delay-1">Navigate global visa requirements, track your applications, and store essential documents in one secure place. Your ultimate travel intelligence companion.</p>
                <div class="hero-cta fade-in delay-2">
                    <a href="#download" class="btn-primary btn-lg">Get Started</a>
                    <a href="#features" class="btn-secondary btn-lg">Learn More</a>
                </div>
            </div>
            <div class="hero-image fade-in delay-3">
                <div class="app-mockup">
                    <div class="mockup-screen">
                        <!-- We can add a screenshot or a generated UI here later -->
                    </div>
                </div>
            </div>
        </div>
    </header>

    <section id="features" class="features">
        <div class="container">
            <h2 class="section-title">Why Choose Visaif?</h2>
            <div class="feature-grid">
                <div class="feature-card">
                    <div class="feature-icon">🛂</div>
                    <h3>Visa Intelligence</h3>
                    <p>Real-time updates on visa requirements for every country based on your citizenship.</p>
                </div>
                <div class="feature-card">
                    <div class="feature-icon">📂</div>
                    <h3>Document Vault</h3>
                    <p>Securely store your passport scans, photos, and travel insurance for offline access.</p>
                </div>
                <div class="feature-card">
                    <div class="feature-icon">🔔</div>
                    <h3>Smart Alerts</h3>
                    <p>Never miss a deadline with automated reminders for visa renewals and document expirations.</p>
                </div>
            </div>
        </div>
    </section>

    <section id="download" class="download">
        <div class="container">
            <div class="download-card">
                <h2>Ready to Start Your Journey?</h2>
                <p>Download Visaif on any platform and travel with confidence.</p>
                <div class="download-grid">
                    <div class="download-dropdown">
                        <a href="#" class="download-btn">
                            <span class="icon">🍎</span>
                            <div class="text">
                                <span>Download for</span>
                                <strong>iOS</strong>
                            </div>
                        </a>
                        <div class="dropdown-content">
                            <a href="https://testflight.apple.com/join/qUqTwPKS" class="dropdown-item">
                                <span class="item-icon">🚀</span>
                                <div class="item-text">
                                    <strong>TestFlight</strong>
                                    <span>Try the beta version</span>
                                </div>
                            </a>
                            <a href="#" class="dropdown-item disabled">
                                <span class="item-icon">🍎</span>
                                <div class="item-text">
                                    <strong>App Store</strong>
                                    <span>Coming Soon</span>
                                </div>
                            </a>
                        </div>
                    </div>
                    <div class="download-dropdown">
                        <a href="#" class="download-btn">
                            <span class="icon">🤖</span>
                            <div class="text">
                                <span>Get it for</span>
                                <strong>Android</strong>
                            </div>
                        </a>
                        <div class="dropdown-content">
                            <a href="/download/android" class="dropdown-item">
                                <span class="item-icon">📦</span>
                                <div class="item-text">
                                    <strong>Download APK</strong>
                                    <span>Direct Installation</span>
                                </div>
                            </a>
                            <a href="/download/android/hash" class="dropdown-item">
                                <span class="item-icon">🔑</span>
                                <div class="item-text">
                                    <strong>SHA-256 Hash</strong>
                                    <span>Verify your download</span>
                                </div>
                            </a>
                            <a href="#" class="dropdown-item disabled">
                                <span class="item-icon">🤖</span>
                                <div class="item-text">
                                    <strong>Google Play</strong>
                                    <span>Currently Unavailable</span>
                                </div>
                            </a>
                        </div>
                    </div>
                    <a href="/download/macos" class="download-btn">
                        <span class="icon">💻</span>
                        <div class="text">
                            <span>Download for</span>
                            <strong>macOS</strong>
                        </div>
                    </a>
                    <a href="/download/windows" class="download-btn">
                        <span class="icon">🪟</span>
                        <div class="text">
                            <span>Download for</span>
                            <strong>Windows</strong>
                        </div>
                    </a>
                    <a href="/download/linux" class="download-btn">
                        <span class="icon">🐧</span>
                        <div class="text">
                            <span>Download for</span>
                            <strong>Linux</strong>
                        </div>
                    </a>
                </div>
            </div>
        </div>
    </section>

    <footer>
        <div class="container">
            <div class="footer-content">
                <div class="footer-logo">Visaif</div>
                <p>&copy; 2026 Visaif. All rights reserved.</p>
                <div class="social-links">
                    <a href="/privacy">Privacy Policy</a>
                    <a href="https://t.me/visa_if">Telegram</a>
                    <a href="javascript:void(0)" onclick="document.getElementById('wechat-modal').style.display='flex'">WeChat Group</a>
                    <a href="#community">Community</a>
                    <a href="#">Twitter</a>
                    <a href="#">Instagram</a>
                </div>
            </div>
        </div>
    </footer>

    <!-- WeChat QR Modal -->
    <div id="wechat-modal" style="display:none; position:fixed; top:0; left:0; width:100%; height:100%; background:rgba(0,0,0,0.8); z-index:1000; justify-content:center; align-items:center; cursor:pointer;" onclick="this.style.display='none'">
        <div style="background:white; padding:20px; border-radius:12px; text-align:center; max-width:90%; position:relative;" onclick="event.stopPropagation()">
            <h3 style="margin-top:0; color:#333;">Scan to join WeChat Group</h3>
            <img src="/assets/wechat_qr.jpg" style="max-width:100%; height:auto;" />
            <p style="margin-bottom:0; color:#666; font-size:14px; margin-top:10px;">If QR code expired, please contact us on Telegram.</p>
        </div>
    </div>

    <script src="/script.js"></script>
</body>
</html>`;
            return new Response(html, {
                headers: { 'content-type': 'text/html;charset=UTF-8' },
            });
        }

        // Serve CSS
        if (url.pathname === '/style.css') {
            const css = `:root {
    --primary: #6366f1;
    --primary-dark: #4f46e5;
    --secondary: #ec4899;
    --bg-dark: #0f172a;
    --text-light: #f8fafc;
    --text-muted: #94a3b8;
    --glass: rgba(255, 255, 255, 0.05);
    --glass-border: rgba(255, 255, 255, 0.1);
}

* {
    margin: 0;
    padding: 0;
    box-sizing: border-box;
}

body {
    font-family: 'Outfit', sans-serif;
    background-color: var(--bg-dark);
    color: var(--text-light);
    line-height: 1.6;
    overflow-x: hidden;
}

.container {
    max-width: 1200px;
    margin: 0 auto;
    padding: 0 2rem;
}

/* Background Blobs */
.background-blobs {
    position: fixed;
    top: 0;
    left: 0;
    width: 100%;
    height: 100%;
    z-index: -1;
    filter: blur(100px);
}

.blob {
    position: absolute;
    border-radius: 50%;
    opacity: 0.4;
}

.blob-1 {
    width: 400px;
    height: 400px;
    background: var(--primary);
    top: -100px;
    left: -100px;
    animation: move 20s infinite alternate;
}

.blob-2 {
    width: 300px;
    height: 300px;
    background: var(--secondary);
    bottom: -50px;
    right: -50px;
    animation: move 25s infinite alternate-reverse;
}

.blob-3 {
    width: 350px;
    height: 350px;
    background: #0ea5e9;
    top: 50%;
    left: 40%;
    animation: move 30s infinite linear;
}

@keyframes move {
    from { transform: translate(0, 0); }
    to { transform: translate(100px, 100px); }
}

/* Navigation */
nav {
    padding: 1.5rem 0;
    position: fixed;
    width: 100%;
    top: 0;
    z-index: 100;
    background: rgba(15, 23, 42, 0.8);
    backdrop-filter: blur(10px);
}

nav .container {
    display: flex;
    justify-content: space-between;
    align-items: center;
}

.logo-text {
    font-size: 1.5rem;
    font-weight: 700;
    letter-spacing: -1px;
}

.nav-links {
    display: flex;
    gap: 2rem;
    align-items: center;
}

.nav-links a {
    text-decoration: none;
    color: var(--text-light);
    font-weight: 500;
    transition: opacity 0.3s;
}

.nav-links a:hover {
    opacity: 0.7;
}

/* Buttons */
.btn-primary {
    background: linear-gradient(135deg, var(--primary), var(--primary-dark));
    color: white;
    padding: 0.75rem 1.5rem;
    border-radius: 50px;
    text-decoration: none;
    font-weight: 600;
    transition: transform 0.3s, box-shadow 0.3s;
    display: inline-block;
}

.btn-primary:hover {
    transform: translateY(-2px);
    box-shadow: 0 10px 20px rgba(99, 102, 241, 0.3);
}

.btn-secondary {
    background: var(--glass);
    border: 1px solid var(--glass-border);
    color: white;
    padding: 0.75rem 1.5rem;
    border-radius: 50px;
    text-decoration: none;
    font-weight: 600;
    transition: background 0.3s;
    display: inline-block;
}

.btn-secondary:hover {
    background: rgba(255, 255, 255, 0.1);
}

.btn-lg {
    padding: 1rem 2.5rem;
    font-size: 1.1rem;
}

/* Hero */
.hero {
    padding: 10rem 0 5rem;
    text-align: center;
}

.hero h1 {
    font-size: 4.5rem;
    font-weight: 800;
    line-height: 1.1;
    margin-bottom: 2rem;
    letter-spacing: -2px;
}

.gradient-text {
    background: linear-gradient(135deg, #818cf8, #c084fc);
    -webkit-background-clip: text;
    -webkit-text-fill-color: transparent;
}

.hero p {
    font-size: 1.25rem;
    color: var(--text-muted);
    max-width: 700px;
    margin: 0 auto 3rem;
}

.hero-cta {
    display: flex;
    gap: 1.5rem;
    justify-content: center;
}

.hero-image {
    margin-top: 5rem;
}

.app-mockup {
    width: 100%;
    max-width: 900px;
    height: 500px;
    margin: 0 auto;
    background: var(--glass);
    border: 1px solid var(--glass-border);
    border-radius: 20px;
    backdrop-filter: blur(20px);
    box-shadow: 0 40px 100px rgba(0, 0, 0, 0.5);
}

/* Features */
.features {
    padding: 8rem 0;
}

.section-title {
    font-size: 3rem;
    text-align: center;
    margin-bottom: 4rem;
    font-weight: 700;
}

.feature-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(300px, 1fr));
    gap: 2rem;
}

.feature-card {
    background: var(--glass);
    border: 1px solid var(--glass-border);
    padding: 3rem;
    border-radius: 24px;
    transition: transform 0.3s;
}

.feature-card:hover {
    transform: translateY(-10px);
}

.feature-icon {
    font-size: 3rem;
    margin-bottom: 1.5rem;
}

.feature-card h3 {
    font-size: 1.5rem;
    margin-bottom: 1rem;
    font-weight: 600;
}

.feature-card p {
    color: var(--text-muted);
}

/* Download Section */
.download {
    padding: 8rem 0;
}

.download-card {
    background: linear-gradient(135deg, rgba(99, 102, 241, 0.1), rgba(236, 72, 153, 0.1));
    border: 1px solid var(--glass-border);
    border-radius: 40px;
    padding: 5rem;
    text-align: center;
}

.download-card h2 {
    font-size: 3.5rem;
    margin-bottom: 1rem;
}

.download-card p {
    color: var(--text-muted);
    font-size: 1.25rem;
    margin-bottom: 4rem;
}

.download-grid {
    display: flex;
    flex-wrap: wrap;
    justify-content: center;
    gap: 1.5rem;
}

.download-btn {
    background: var(--bg-dark);
    border: 1px solid var(--glass-border);
    padding: 1rem 2rem;
    border-radius: 16px;
    display: flex;
    align-items: center;
    gap: 1rem;
    text-decoration: none;
    color: white;
    transition: background 0.3s;
}

.download-btn:hover {
    background: rgba(255, 255, 255, 0.05);
}

.download-btn .icon {
    font-size: 2rem;
}

.download-btn .text {
    text-align: left;
}

.download-btn .text span {
    display: block;
    font-size: 0.8rem;
    color: var(--text-muted);
}

.download-btn .text strong {
    font-size: 1.2rem;
}

/* Dropdown Logic */
.download-dropdown {
    position: relative;
}

.dropdown-content {
    display: none;
    position: absolute;
    bottom: 110%;
    left: 50%;
    transform: translateX(-50%);
    background: rgba(15, 23, 42, 0.9);
    backdrop-filter: blur(20px);
    border: 1px solid var(--glass-border);
    border-radius: 20px;
    padding: 1rem;
    min-width: 250px;
    z-index: 1000;
    box-shadow: 0 20px 50px rgba(0, 0, 0, 0.5);
    animation: dropdownFadeIn 0.3s ease-out;
}

.download-dropdown:hover .dropdown-content,
.download-dropdown.active .dropdown-content {
    display: block;
}

/* Safety bridge to prevent losing hover when moving from button to menu */
.download-dropdown::after {
    content: '';
    position: absolute;
    bottom: 100%;
    left: 0;
    width: 100%;
    height: 20px; /* Bridge the gap */
    display: none;
}

.download-dropdown:hover::after {
    display: block;
}

.dropdown-item {
    display: flex;
    align-items: center;
    gap: 1rem;
    padding: 1rem;
    text-decoration: none;
    color: white;
    border-radius: 12px;
    transition: background 0.3s, transform 0.2s;
}

.dropdown-item:hover {
    background: rgba(255, 255, 255, 0.05);
    transform: scale(1.02);
}

.dropdown-item.disabled {
    opacity: 0.5;
    cursor: default;
    pointer-events: none;
}

.item-icon {
    font-size: 1.5rem;
}

.item-text {
    text-align: left;
}

.item-text strong {
    display: block;
    font-size: 1rem;
}

.item-text span {
    font-size: 0.8rem;
    color: var(--text-muted);
}

/* Footer */
footer {
    padding: 4rem 0;
    border-top: 1px solid var(--glass-border);
}

.footer-content {
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 2rem;
}

.footer-logo {
    font-size: 2rem;
    font-weight: 800;
}

.social-links {
    display: flex;
    gap: 2rem;
}

.social-links a {
    color: var(--text-muted);
    text-decoration: none;
}

/* Animations */
.fade-in {
    opacity: 0;
    animation: fadeIn 1s forwards;
}

.delay-1 { animation-delay: 0.2s; }
.delay-2 { animation-delay: 0.4s; }
.delay-3 { animation-delay: 0.6s; }

@keyframes fadeIn {
    from { opacity: 0; transform: translateY(20px); }
    to { opacity: 1; transform: translateY(0); }
}

@keyframes dropdownFadeIn {
    from { 
        opacity: 0; 
        transform: translateX(-50%) translateY(10px); 
    }
    to { 
        opacity: 1; 
        transform: translateX(-50%) translateY(0); 
    }
}

@media (max-width: 768px) {
    .hero h1 { font-size: 3rem; }
    .hero p { font-size: 1.1rem; }
    .download-card { padding: 3rem 1.5rem; }
    .download-card h2 { font-size: 2.5rem; }
}
`;
            return new Response(css, {
                headers: { 'content-type': 'text/css;charset=UTF-8' },
            });
        }

        // Serve JS
        if (url.pathname === '/script.js') {
            const js = `
                console.log('Visaif landing page loaded');
                
                const dropdowns = document.querySelectorAll('.download-dropdown');
                const timeouts = new Map();

                dropdowns.forEach(dropdown => {
                    dropdown.addEventListener('mouseenter', () => {
                        // Close all other dropdowns immediately
                        dropdowns.forEach(other => {
                            if (other !== dropdown) {
                                other.classList.remove('active');
                                if (timeouts.has(other)) {
                                    clearTimeout(timeouts.get(other));
                                    timeouts.delete(other);
                                }
                            }
                        });

                        // Clear hide timeout for this one
                        if (timeouts.has(dropdown)) {
                            clearTimeout(timeouts.get(dropdown));
                            timeouts.delete(dropdown);
                        }
                        dropdown.classList.add('active');
                    });

                    dropdown.addEventListener('mouseleave', () => {
                        // Keep visible for 3 seconds after mouse leaves
                        const timeout = setTimeout(() => {
                            dropdown.classList.remove('active');
                            timeouts.delete(dropdown);
                        }, 3000);
                        timeouts.set(dropdown, timeout);
                    });
                });
            `;
            return new Response(js, {
                headers: { 'content-type': 'application/javascript;charset=UTF-8' },
            });
        }

        return new Response('Not Found', { status: 404 });
    },
};
