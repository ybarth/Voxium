// Voxium Responsive UI System
// Comprehensive resizable, collapsible UI with auto-detection

class VoxiumResponsiveUI {
  constructor() {
    // Device and screen detection
    this.deviceInfo = this.detectDevice();
    this.screenInfo = this.detectScreen();
    
    // UI State management
    this.uiState = {
      panels: {},
      layout: 'auto',
      theme: 'auto',
      fontSize: 'auto',
      compactMode: false
    };
    
    // Panel configurations
    this.panels = {
      navigation: { 
        minWidth: 200, 
        maxWidth: 400, 
        defaultWidth: 250,
        collapsible: true,
        resizable: true,
        priority: 1
      },
      content: { 
        minWidth: 300, 
        flexGrow: 1,
        priority: 0 
      },
      controls: { 
        minHeight: 100, 
        maxHeight: 300, 
        defaultHeight: 150,
        collapsible: true,
        resizable: true,
        priority: 2
      },
      transcript: { 
        minWidth: 250, 
        maxWidth: 500, 
        defaultWidth: 300,
        collapsible: true,
        resizable: true,
        priority: 3
      }
    };
    
    // Resize observers
    this.resizeObservers = new Map();
    this.resizeHandles = new Map();
    
    // Initialize
    this.init();
  }
  
  // Device Detection
  detectDevice() {
    const ua = navigator.userAgent;
    const platform = navigator.platform;
    
    return {
      type: this.getDeviceType(),
      os: this.getOS(),
      browser: this.getBrowser(),
      hasTouch: 'ontouchstart' in window,
      hasMouse: matchMedia('(pointer: fine)').matches,
      orientation: this.getOrientation(),
      pixelRatio: window.devicePixelRatio || 1,
      memory: navigator.deviceMemory || 'unknown',
      cores: navigator.hardwareConcurrency || 'unknown'
    };
  }
  
  getDeviceType() {
    const width = window.innerWidth;
    
    if (/Mobi|Android/i.test(navigator.userAgent)) {
      return width < 768 ? 'phone' : 'tablet';
    }
    
    if (width < 768) return 'phone';
    if (width < 1024) return 'tablet';
    if (width < 1440) return 'laptop';
    return 'desktop';
  }
  
  getOS() {
    const ua = navigator.userAgent;
    if (/Win/i.test(ua)) return 'windows';
    if (/Mac/i.test(ua)) return 'macos';
    if (/Linux/i.test(ua)) return 'linux';
    if (/Android/i.test(ua)) return 'android';
    if (/iOS|iPhone|iPad/i.test(ua)) return 'ios';
    return 'unknown';
  }
  
  getBrowser() {
    const ua = navigator.userAgent;
    if (/Chrome/i.test(ua) && !/Edg/i.test(ua)) return 'chrome';
    if (/Safari/i.test(ua) && !/Chrome/i.test(ua)) return 'safari';
    if (/Firefox/i.test(ua)) return 'firefox';
    if (/Edg/i.test(ua)) return 'edge';
    return 'unknown';
  }
  
  getOrientation() {
    if (window.screen && window.screen.orientation) {
      return window.screen.orientation.type.includes('portrait') ? 'portrait' : 'landscape';
    }
    return window.innerHeight > window.innerWidth ? 'portrait' : 'landscape';
  }
  
  // Screen Detection
  detectScreen() {
    const width = window.screen.width;
    const height = window.screen.height;
    const availWidth = window.screen.availWidth;
    const availHeight = window.screen.availHeight;
    
    return {
      width,
      height,
      availWidth,
      availHeight,
      colorDepth: window.screen.colorDepth,
      pixelDepth: window.screen.pixelDepth,
      viewport: {
        width: window.innerWidth,
        height: window.innerHeight
      },
      dpi: this.calculateDPI(),
      aspectRatio: this.calculateAspectRatio(),
      isHighDensity: window.devicePixelRatio > 1,
      supportsHDR: this.detectHDR()
    };
  }
  
  calculateDPI() {
    // Create a temporary element to measure actual DPI
    const div = document.createElement('div');
    div.style.width = '1in';
    div.style.visibility = 'hidden';
    div.style.position = 'absolute';
    document.body.appendChild(div);
    const dpi = div.offsetWidth;
    document.body.removeChild(div);
    return dpi;
  }
  
  calculateAspectRatio() {
    const gcd = (a, b) => b === 0 ? a : gcd(b, a % b);
    const width = window.screen.width;
    const height = window.screen.height;
    const divisor = gcd(width, height);
    return `${width / divisor}:${height / divisor}`;
  }
  
  detectHDR() {
    return window.matchMedia('(dynamic-range: high)').matches;
  }
  
  // Auto Layout Detection
  detectOptimalLayout() {
    const { type } = this.deviceInfo;
    const { viewport } = this.screenInfo;
    
    if (type === 'phone' || viewport.width < 768) {
      return {
        layout: 'mobile',
        panels: {
          navigation: { visible: false, position: 'overlay' },
          content: { visible: true, position: 'main' },
          controls: { visible: true, position: 'bottom', height: 80 },
          transcript: { visible: false, position: 'overlay' }
        }
      };
    }
    
    if (type === 'tablet' || viewport.width < 1024) {
      return {
        layout: 'tablet',
        panels: {
          navigation: { visible: true, position: 'left', width: 200 },
          content: { visible: true, position: 'main' },
          controls: { visible: true, position: 'bottom', height: 120 },
          transcript: { visible: false, position: 'right' }
        }
      };
    }
    
    return {
      layout: 'desktop',
      panels: {
        navigation: { visible: true, position: 'left', width: 250 },
        content: { visible: true, position: 'main' },
        controls: { visible: true, position: 'bottom', height: 150 },
        transcript: { visible: true, position: 'right', width: 300 }
      }
    };
  }
  
  // Initialize UI System
  init() {
    this.createStyles();
    this.setupPanels();
    this.applyOptimalLayout();
    this.setupEventListeners();
    this.setupResizeObserver();
    this.loadUserPreferences();
  }
  
  createStyles() {
    const style = document.createElement('style');
    style.innerHTML = `
      /* Voxium Responsive UI Styles */
      .voxium-container {
        display: flex;
        height: 100vh;
        width: 100vw;
        overflow: hidden;
        background: var(--voxium-bg, #f5f5f5);
        font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
      }
      
      .voxium-panel {
        position: relative;
        overflow: hidden;
        transition: all 0.3s ease;
        background: var(--panel-bg, white);
        border: 1px solid var(--border-color, #e0e0e0);
      }
      
      .voxium-panel.collapsed {
        width: 40px !important;
        min-width: 40px !important;
      }
      
      .voxium-panel.collapsed .panel-content {
        display: none;
      }
      
      .voxium-panel-header {
        display: flex;
        align-items: center;
        justify-content: space-between;
        padding: 10px;
        background: var(--header-bg, #f8f8f8);
        border-bottom: 1px solid var(--border-color, #e0e0e0);
        cursor: move;
        user-select: none;
      }
      
      .voxium-panel-controls {
        display: flex;
        gap: 5px;
      }
      
      .voxium-panel-button {
        width: 24px;
        height: 24px;
        border: none;
        background: none;
        cursor: pointer;
        display: flex;
        align-items: center;
        justify-content: center;
        border-radius: 4px;
        transition: background 0.2s;
      }
      
      .voxium-panel-button:hover {
        background: rgba(0, 0, 0, 0.1);
      }
      
      .voxium-resize-handle {
        position: absolute;
        background: transparent;
        z-index: 10;
      }
      
      .voxium-resize-handle:hover {
        background: var(--accent-color, #007bff);
        opacity: 0.5;
      }
      
      .voxium-resize-handle.horizontal {
        height: 100%;
        width: 6px;
        cursor: ew-resize;
      }
      
      .voxium-resize-handle.vertical {
        width: 100%;
        height: 6px;
        cursor: ns-resize;
      }
      
      .voxium-resize-handle.right {
        right: 0;
        top: 0;
      }
      
      .voxium-resize-handle.left {
        left: 0;
        top: 0;
      }
      
      .voxium-resize-handle.bottom {
        bottom: 0;
        left: 0;
      }
      
      .voxium-resize-handle.top {
        top: 0;
        left: 0;
      }
      
      /* Responsive adjustments */
      @media (max-width: 768px) {
        .voxium-container {
          flex-direction: column;
        }
        
        .voxium-panel.overlay {
          position: absolute;
          z-index: 100;
          box-shadow: 0 2px 10px rgba(0, 0, 0, 0.2);
        }
        
        .voxium-panel-header {
          padding: 8px;
        }
      }
      
      /* Accessibility */
      .voxium-panel:focus-within {
        outline: 2px solid var(--focus-color, #4A90E2);
        outline-offset: 2px;
      }
      
      /* High contrast mode */
      @media (prefers-contrast: high) {
        .voxium-panel {
          border-width: 2px;
        }
        
        .voxium-panel-button:hover {
          background: rgba(0, 0, 0, 0.3);
        }
      }
      
      /* Reduced motion */
      @media (prefers-reduced-motion: reduce) {
        .voxium-panel {
          transition: none;
        }
      }
    `;
    document.head.appendChild(style);
  }
  
  // Panel Management
  setupPanels() {
    const container = document.querySelector('.voxium-container') || this.createContainer();
    
    Object.entries(this.panels).forEach(([name, config]) => {
      const panel = this.createPanel(name, config);
      container.appendChild(panel);
      this.uiState.panels[name] = {
        element: panel,
        config,
        visible: true,
        collapsed: false
      };
    });
  }
  
  createContainer() {
    const container = document.createElement('div');
    container.className = 'voxium-container';
    document.body.appendChild(container);
    return container;
  }
  
  createPanel(name, config) {
    const panel = document.createElement('div');
    panel.className = `voxium-panel voxium-panel-${name}`;
    panel.setAttribute('role', 'region');
    panel.setAttribute('aria-label', `${name} panel`);
    panel.id = `voxium-panel-${name}`;
    
    // Apply initial dimensions
    if (config.defaultWidth) {
      panel.style.width = `${config.defaultWidth}px`;
      panel.style.minWidth = `${config.minWidth || 0}px`;
      if (config.maxWidth) panel.style.maxWidth = `${config.maxWidth}px`;
    }
    
    if (config.defaultHeight) {
      panel.style.height = `${config.defaultHeight}px`;
      panel.style.minHeight = `${config.minHeight || 0}px`;
      if (config.maxHeight) panel.style.maxHeight = `${config.maxHeight}px`;
    }
    
    if (config.flexGrow) {
      panel.style.flexGrow = config.flexGrow;
    }
    
    // Add header with controls
    const header = this.createPanelHeader(name, config);
    panel.appendChild(header);
    
    // Add content area
    const content = document.createElement('div');
    content.className = 'panel-content';
    content.id = `${name}-content`;
    panel.appendChild(content);
    
    // Add resize handles if resizable
    if (config.resizable) {
      this.addResizeHandles(panel, name);
    }
    
    return panel;
  }
  
  createPanelHeader(name, config) {
    const header = document.createElement('div');
    header.className = 'voxium-panel-header';
    
    const title = document.createElement('h3');
    title.textContent = name.charAt(0).toUpperCase() + name.slice(1);
    title.style.margin = '0';
    title.style.fontSize = '14px';
    header.appendChild(title);
    
    const controls = document.createElement('div');
    controls.className = 'voxium-panel-controls';
    
    // Collapse/Expand button
    if (config.collapsible) {
      const collapseBtn = this.createControlButton('collapse', '◀', 'Collapse panel');
      collapseBtn.addEventListener('click', () => this.togglePanel(name));
      controls.appendChild(collapseBtn);
    }
    
    // Hide button
    const hideBtn = this.createControlButton('hide', '✕', 'Hide panel');
    hideBtn.addEventListener('click', () => this.hidePanel(name));
    controls.appendChild(hideBtn);
    
    header.appendChild(controls);
    return header;
  }
  
  createControlButton(type, icon, label) {
    const button = document.createElement('button');
    button.className = `voxium-panel-button voxium-${type}`;
    button.innerHTML = icon;
    button.setAttribute('aria-label', label);
    button.setAttribute('title', label);
    return button;
  }
  
  // Resize Functionality
  addResizeHandles(panel, name) {
    const config = this.panels[name];
    const handles = [];
    
    if (config.defaultWidth || config.minWidth || config.maxWidth) {
      // Right resize handle
      const rightHandle = document.createElement('div');
      rightHandle.className = 'voxium-resize-handle horizontal right';
      panel.appendChild(rightHandle);
      handles.push({ element: rightHandle, direction: 'horizontal', side: 'right' });
    }
    
    if (config.defaultHeight || config.minHeight || config.maxHeight) {
      // Bottom resize handle
      const bottomHandle = document.createElement('div');
      bottomHandle.className = 'voxium-resize-handle vertical bottom';
      panel.appendChild(bottomHandle);
      handles.push({ element: bottomHandle, direction: 'vertical', side: 'bottom' });
    }
    
    // Setup resize functionality
    handles.forEach(handle => {
      this.setupResize(handle.element, panel, handle.direction, name);
    });
    
    this.resizeHandles.set(name, handles);
  }
  
  setupResize(handle, panel, direction, panelName) {
    let isResizing = false;
    let startPos = 0;
    let startSize = 0;
    
    const startResize = (e) => {
      isResizing = true;
      startPos = direction === 'horizontal' ? e.clientX : e.clientY;
      startSize = direction === 'horizontal' ? panel.offsetWidth : panel.offsetHeight;
      document.body.style.cursor = direction === 'horizontal' ? 'ew-resize' : 'ns-resize';
      
      // Prevent text selection during resize
      e.preventDefault();
      document.body.style.userSelect = 'none';
    };
    
    const doResize = (e) => {
      if (!isResizing) return;
      
      const currentPos = direction === 'horizontal' ? e.clientX : e.clientY;
      const diff = currentPos - startPos;
      const newSize = startSize + diff;
      
      const config = this.panels[panelName];
      const minSize = direction === 'horizontal' ? config.minWidth : config.minHeight;
      const maxSize = direction === 'horizontal' ? config.maxWidth : config.maxHeight;
      
      // Apply constraints
      const constrainedSize = Math.max(minSize || 0, Math.min(newSize, maxSize || Infinity));
      
      if (direction === 'horizontal') {
        panel.style.width = `${constrainedSize}px`;
      } else {
        panel.style.height = `${constrainedSize}px`;
      }
      
      // Emit resize event
      this.emitResizeEvent(panelName, direction, constrainedSize);
    };
    
    const stopResize = () => {
      if (!isResizing) return;
      
      isResizing = false;
      document.body.style.cursor = '';
      document.body.style.userSelect = '';
      
      // Save new size to preferences
      this.savePreferences();
    };
    
    handle.addEventListener('mousedown', startResize);
    handle.addEventListener('touchstart', (e) => {
      startResize(e.touches[0]);
    });
    
    document.addEventListener('mousemove', doResize);
    document.addEventListener('touchmove', (e) => {
      doResize(e.touches[0]);
    });
    
    document.addEventListener('mouseup', stopResize);
    document.addEventListener('touchend', stopResize);
  }
  
  // Panel Visibility Management
  togglePanel(name) {
    const panel = this.uiState.panels[name];
    if (!panel) return;
    
    panel.collapsed = !panel.collapsed;
    panel.element.classList.toggle('collapsed', panel.collapsed);
    
    // Update collapse button
    const collapseBtn = panel.element.querySelector('.voxium-collapse');
    if (collapseBtn) {
      collapseBtn.innerHTML = panel.collapsed ? '▶' : '◀';
      collapseBtn.setAttribute('aria-label', 
        panel.collapsed ? 'Expand panel' : 'Collapse panel'
      );
    }
    
    // Announce state change for screen readers
    this.announceStateChange(`${name} panel ${panel.collapsed ? 'collapsed' : 'expanded'}`);
    
    this.savePreferences();
  }
  
  hidePanel(name) {
    const panel = this.uiState.panels[name];
    if (!panel) return;
    
    panel.visible = false;
    panel.element.style.display = 'none';
    
    // Announce state change
    this.announceStateChange(`${name} panel hidden`);
    
    this.savePreferences();
  }
  
  showPanel(name) {
    const panel = this.uiState.panels[name];
    if (!panel) return;
    
    panel.visible = true;
    panel.element.style.display = '';
    
    // Announce state change
    this.announceStateChange(`${name} panel shown`);
    
    this.savePreferences();
  }
  
  // Auto Layout Application
  applyOptimalLayout() {
    const optimal = this.detectOptimalLayout();
    this.uiState.layout = optimal.layout;
    
    // Apply panel configurations
    Object.entries(optimal.panels).forEach(([name, settings]) => {
      const panel = this.uiState.panels[name];
      if (!panel) return;
      
      // Apply visibility
      if (settings.visible) {
        this.showPanel(name);
      } else {
        this.hidePanel(name);
      }
      
      // Apply dimensions
      if (settings.width) {
        panel.element.style.width = `${settings.width}px`;
      }
      if (settings.height) {
        panel.element.style.height = `${settings.height}px`;
      }
      
      // Apply position classes
      if (settings.position) {
        panel.element.classList.add(`position-${settings.position}`);
      }
    });
    
    // Apply font size based on device
    this.applyOptimalFontSize();
    
    // Apply theme based on system preference
    this.applyOptimalTheme();
  }
  
  applyOptimalFontSize() {
    const { type } = this.deviceInfo;
    const { dpi } = this.screenInfo;
    
    let baseFontSize = 16;
    
    // Adjust for device type
    if (type === 'phone') {
      baseFontSize = 14;
    } else if (type === 'tablet') {
      baseFontSize = 15;
    } else if (dpi > 120) {
      // High DPI desktop
      baseFontSize = 18;
    }
    
    document.documentElement.style.setProperty('--voxium-base-font', `${baseFontSize}px`);
  }
  
  applyOptimalTheme() {
    const prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches;
    const prefersHighContrast = window.matchMedia('(prefers-contrast: high)').matches;
    
    if (prefersHighContrast) {
      this.applyTheme('high-contrast');
    } else if (prefersDark) {
      this.applyTheme('dark');
    } else {
      this.applyTheme('light');
    }
  }
  
  applyTheme(theme) {
    const themes = {
      light: {
        '--voxium-bg': '#f5f5f5',
        '--panel-bg': '#ffffff',
        '--header-bg': '#f8f8f8',
        '--border-color': '#e0e0e0',
        '--text-color': '#333333',
        '--accent-color': '#007bff'
      },
      dark: {
        '--voxium-bg': '#1a1a1a',
        '--panel-bg': '#2d2d2d',
        '--header-bg': '#333333',
        '--border-color': '#444444',
        '--text-color': '#ffffff',
        '--accent-color': '#0d6efd'
      },
      'high-contrast': {
        '--voxium-bg': '#000000',
        '--panel-bg': '#000000',
        '--header-bg': '#ffffff',
        '--border-color': '#ffffff',
        '--text-color': '#ffffff',
        '--accent-color': '#ffff00'
      }
    };
    
    const themeVars = themes[theme] || themes.light;
    Object.entries(themeVars).forEach(([prop, value]) => {
      document.documentElement.style.setProperty(prop, value);
    });
    
    this.uiState.theme = theme;
  }
  
  // Event Listeners
  setupEventListeners() {
    // Window resize
    let resizeTimeout;
    window.addEventListener('resize', () => {
      clearTimeout(resizeTimeout);
      resizeTimeout = setTimeout(() => {
        this.handleWindowResize();
      }, 250);
    });
    
    // Orientation change
    window.addEventListener('orientationchange', () => {
      this.handleOrientationChange();
    });
    
    // Theme change
    window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', (e) => {
      if (this.uiState.theme === 'auto') {
        this.applyOptimalTheme();
      }
    });
    
    // Keyboard shortcuts
    document.addEventListener('keydown', (e) => {
      this.handleKeyboardShortcuts(e);
    });
  }
  
  handleWindowResize() {
    // Update screen info
    this.screenInfo = this.detectScreen();
    
    // Check if we need to switch layouts
    const currentType = this.deviceInfo.type;
    const newType = this.getDeviceType();
    
    if (currentType !== newType) {
      this.deviceInfo.type = newType;
      if (this.uiState.layout === 'auto') {
        this.applyOptimalLayout();
      }
    }
    
    // Emit resize event
    this.emitEvent('windowResize', {
      viewport: this.screenInfo.viewport,
      deviceType: this.deviceInfo.type
    });
  }
  
  handleOrientationChange() {
    const newOrientation = this.getOrientation();
    this.deviceInfo.orientation = newOrientation;
    
    // Reapply layout for new orientation
    if (this.uiState.layout === 'auto') {
      this.applyOptimalLayout();
    }
    
    this.emitEvent('orientationChange', { orientation: newOrientation });
  }
  
  handleKeyboardShortcuts(e) {
    // Ctrl/Cmd + Shift + P: Toggle panel visibility menu
    if ((e.ctrlKey || e.metaKey) && e.shiftKey && e.key === 'P') {
      e.preventDefault();
      this.showPanelMenu();
    }
    
    // Ctrl/Cmd + B: Toggle navigation panel
    if ((e.ctrlKey || e.metaKey) && e.key === 'b') {
      e.preventDefault();
      this.togglePanel('navigation');
    }
    
    // Ctrl/Cmd + T: Toggle transcript panel
    if ((e.ctrlKey || e.metaKey) && e.key === 't') {
      e.preventDefault();
      this.togglePanel('transcript');
    }
    
    // F11: Toggle fullscreen
    if (e.key === 'F11') {
      e.preventDefault();
      this.toggleFullscreen();
    }
  }
  
  // Resize Observer for content adaptation
  setupResizeObserver() {
    const resizeObserver = new ResizeObserver(entries => {
      entries.forEach(entry => {
        const panelName = entry.target.id.replace('voxium-panel-', '');
        this.handlePanelResize(panelName, entry.contentRect);
      });
    });
    
    // Observe all panels
    Object.values(this.uiState.panels).forEach(panel => {
      resizeObserver.observe(panel.element);
    });
  }
  
  handlePanelResize(panelName, rect) {
    // Adapt content based on available space
    const panel = this.uiState.panels[panelName];
    if (!panel) return;
    
    // Add compact mode for small panels
    if (rect.width < 300 || rect.height < 200) {
      panel.element.classList.add('compact');
    } else {
      panel.element.classList.remove('compact');
    }
    
    // Emit panel resize event
    this.emitEvent('panelResize', { panel: panelName, rect });
  }
  
  // Preferences Management
  savePreferences() {
    const preferences = {
      layout: this.uiState.layout,
      theme: this.uiState.theme,
      fontSize: this.uiState.fontSize,
      panels: {}
    };
    
    // Save panel states
    Object.entries(this.uiState.panels).forEach(([name, panel]) => {
      preferences.panels[name] = {
        visible: panel.visible,
        collapsed: panel.collapsed,
        width: panel.element.offsetWidth,
        height: panel.element.offsetHeight
      };
    });
    
    localStorage.setItem('voxium-ui-preferences', JSON.stringify(preferences));
  }
  
  loadUserPreferences() {
    const saved = localStorage.getItem('voxium-ui-preferences');
    if (!saved) return;
    
    try {
      const preferences = JSON.parse(saved);
      
      // Apply saved layout unless in auto mode
      if (preferences.layout !== 'auto') {
        this.uiState.layout = preferences.layout;
      }
      
      // Apply theme
      if (preferences.theme) {
        this.uiState.theme = preferences.theme;
        if (preferences.theme !== 'auto') {
          this.applyTheme(preferences.theme);
        }
      }
      
      // Apply panel preferences
      if (preferences.panels) {
        Object.entries(preferences.panels).forEach(([name, settings]) => {
          const panel = this.uiState.panels[name];
          if (!panel) return;
          
          // Apply dimensions
          if (settings.width) {
            panel.element.style.width = `${settings.width}px`;
          }
          if (settings.height) {
            panel.element.style.height = `${settings.height}px`;
          }
          
          // Apply visibility
          if (!settings.visible) {
            this.hidePanel(name);
          }
          
          // Apply collapsed state
          if (settings.collapsed) {
            this.togglePanel(name);
          }
        });
      }
    } catch (e) {
      console.error('Failed to load preferences:', e);
    }
  }
  
  // Utility Methods
  emitEvent(eventName, data) {
    const event = new CustomEvent(`voxium:${eventName}`, { detail: data });
    window.dispatchEvent(event);
  }
  
  emitResizeEvent(panel, direction, size) {
    this.emitEvent('panelResize', { panel, direction, size });
  }
  
  announceStateChange(message) {
    // Create temporary aria-live region for announcements
    const announcement = document.createElement('div');
    announcement.setAttribute('role', 'status');
    announcement.setAttribute('aria-live', 'polite');
    announcement.style.position = 'absolute';
    announcement.style.left = '-10000px';
    announcement.textContent = message;
    document.body.appendChild(announcement);
    
    setTimeout(() => {
      document.body.removeChild(announcement);
    }, 1000);
  }
  
  // Public API Methods
  setLayout(layout) {
    this.uiState.layout = layout;
    if (layout === 'auto') {
      this.applyOptimalLayout();
    }
    this.savePreferences();
  }
  
  setTheme(theme) {
    this.uiState.theme = theme;
    if (theme === 'auto') {
      this.applyOptimalTheme();
    } else {
      this.applyTheme(theme);
    }
    this.savePreferences();
  }
  
  getDeviceInfo() {
    return this.deviceInfo;
  }
  
  getScreenInfo() {
    return this.screenInfo;
  }
  
  getPanelState(panelName) {
    return this.uiState.panels[panelName];
  }
  
  showPanelMenu() {
    // Implementation for panel visibility menu
    console.log('Panel menu would appear here');
  }
  
  toggleFullscreen() {
    if (!document.fullscreenElement) {
      document.documentElement.requestFullscreen();
    } else {
      document.exitFullscreen();
    }
  }
}

// Initialize the responsive UI system
const voxiumUI = new VoxiumResponsiveUI();

// Export for use in other modules
window.VoxiumResponsiveUI = VoxiumResponsiveUI;