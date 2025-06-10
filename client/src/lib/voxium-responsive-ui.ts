// Voxium Responsive UI System
// Comprehensive resizable, collapsible UI with auto-detection

interface DeviceInfo {
  type: 'phone' | 'tablet' | 'laptop' | 'desktop';
  os: 'windows' | 'macos' | 'linux' | 'android' | 'ios' | 'unknown';
  browser: 'chrome' | 'safari' | 'firefox' | 'edge' | 'unknown';
  hasTouch: boolean;
  hasMouse: boolean;
  orientation: 'portrait' | 'landscape';
  pixelRatio: number;
  memory: number | 'unknown';
  cores: number | 'unknown';
}

interface ScreenInfo {
  width: number;
  height: number;
  availWidth: number;
  availHeight: number;
  viewport: { width: number; height: number };
  dpi: number;
  aspectRatio: string;
  isHighDensity: boolean;
  supportsHDR: boolean;
}

interface PanelConfig {
  minWidth?: number;
  maxWidth?: number;
  defaultWidth?: number;
  minHeight?: number;
  maxHeight?: number;
  defaultHeight?: number;
  flexGrow?: number;
  collapsible?: boolean;
  resizable?: boolean;
  priority: number;
}

interface PanelState {
  element: HTMLElement;
  config: PanelConfig;
  visible: boolean;
  collapsed: boolean;
}

interface UIState {
  panels: Record<string, PanelState>;
  layout: 'auto' | 'mobile' | 'tablet' | 'desktop';
  theme: 'auto' | 'light' | 'dark' | 'high-contrast';
  fontSize: 'auto' | 'small' | 'medium' | 'large';
  compactMode: boolean;
}

export class VoxiumResponsiveUI extends EventTarget {
  public deviceInfo: DeviceInfo;
  public screenInfo: ScreenInfo;
  private uiState: UIState;
  private panels: Record<string, PanelConfig>;
  private resizeObservers: Map<string, ResizeObserver>;
  private resizeHandles: Map<string, Array<{ element: HTMLElement; direction: string; side: string }>>;

  constructor() {
    super();
    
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
    
    // Initialize observers
    this.resizeObservers = new Map();
    this.resizeHandles = new Map();
    
    // Initialize
    this.init();
  }

  // Device Detection
  private detectDevice(): DeviceInfo {
    return {
      type: this.getDeviceType(),
      os: this.getOS(),
      browser: this.getBrowser(),
      hasTouch: 'ontouchstart' in window,
      hasMouse: matchMedia('(pointer: fine)').matches,
      orientation: this.getOrientation(),
      pixelRatio: window.devicePixelRatio || 1,
      memory: (navigator as any).deviceMemory || 'unknown',
      cores: navigator.hardwareConcurrency || 'unknown'
    };
  }

  private getDeviceType(): DeviceInfo['type'] {
    const width = window.innerWidth;
    
    if (/Mobi|Android/i.test(navigator.userAgent)) {
      return width < 768 ? 'phone' : 'tablet';
    }
    
    if (width < 768) return 'phone';
    if (width < 1024) return 'tablet';
    if (width < 1440) return 'laptop';
    return 'desktop';
  }

  private getOS(): DeviceInfo['os'] {
    const ua = navigator.userAgent;
    if (/Win/i.test(ua)) return 'windows';
    if (/Mac/i.test(ua)) return 'macos';
    if (/Linux/i.test(ua)) return 'linux';
    if (/Android/i.test(ua)) return 'android';
    if (/iOS|iPhone|iPad/i.test(ua)) return 'ios';
    return 'unknown';
  }

  private getBrowser(): DeviceInfo['browser'] {
    const ua = navigator.userAgent;
    if (/Chrome/i.test(ua) && !/Edg/i.test(ua)) return 'chrome';
    if (/Safari/i.test(ua) && !/Chrome/i.test(ua)) return 'safari';
    if (/Firefox/i.test(ua)) return 'firefox';
    if (/Edg/i.test(ua)) return 'edge';
    return 'unknown';
  }

  private getOrientation(): DeviceInfo['orientation'] {
    if (window.screen && (window.screen as any).orientation) {
      return (window.screen as any).orientation.type.includes('portrait') ? 'portrait' : 'landscape';
    }
    return window.innerHeight > window.innerWidth ? 'portrait' : 'landscape';
  }

  // Screen Detection
  private detectScreen(): ScreenInfo {
    const width = window.screen.width;
    const height = window.screen.height;
    const availWidth = window.screen.availWidth;
    const availHeight = window.screen.availHeight;
    
    return {
      width,
      height,
      availWidth,
      availHeight,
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

  private calculateDPI(): number {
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

  private calculateAspectRatio(): string {
    const gcd = (a: number, b: number): number => b === 0 ? a : gcd(b, a % b);
    const width = window.screen.width;
    const height = window.screen.height;
    const divisor = gcd(width, height);
    return `${width / divisor}:${height / divisor}`;
  }

  private detectHDR(): boolean {
    return window.matchMedia('(dynamic-range: high)').matches;
  }

  // Auto Layout Detection
  public detectOptimalLayout() {
    const { type } = this.deviceInfo;
    const { viewport } = this.screenInfo;
    
    if (type === 'phone' || viewport.width < 768) {
      return {
        layout: 'mobile' as const,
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
        layout: 'tablet' as const,
        panels: {
          navigation: { visible: true, position: 'left', width: 200 },
          content: { visible: true, position: 'main' },
          controls: { visible: true, position: 'bottom', height: 120 },
          transcript: { visible: false, position: 'right' }
        }
      };
    }
    
    return {
      layout: 'desktop' as const,
      panels: {
        navigation: { visible: true, position: 'left', width: 250 },
        content: { visible: true, position: 'main' },
        controls: { visible: true, position: 'bottom', height: 150 },
        transcript: { visible: true, position: 'right', width: 300 }
      }
    };
  }

  // Initialize UI System
  private init(): void {
    this.createStyles();
    this.setupPanels();
    this.applyOptimalLayout();
    this.setupEventListeners();
    this.setupResizeObserver();
    this.loadUserPreferences();
    
    // Emit ready event
    this.dispatchEvent(new CustomEvent('voxium:ready'));
  }

  private createStyles(): void {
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
        display: flex;
        flex-direction: column;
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
        padding: 8px 12px;
        background: var(--header-bg, #f8f8f8);
        border-bottom: 1px solid var(--border-color, #e0e0e0);
        cursor: move;
        user-select: none;
        min-height: 40px;
        flex-shrink: 0;
      }
      
      .voxium-panel-title {
        margin: 0;
        font-size: 14px;
        font-weight: 600;
        color: var(--text-color, #333);
      }
      
      .voxium-panel-controls {
        display: flex;
        gap: 4px;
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
        color: var(--text-color, #666);
      }
      
      .voxium-panel-button:hover {
        background: rgba(0, 0, 0, 0.1);
      }
      
      .panel-content {
        flex: 1;
        overflow: auto;
        padding: 12px;
      }
      
      .voxium-resize-handle {
        position: absolute;
        background: transparent;
        z-index: 10;
        transition: background 0.2s;
      }
      
      .voxium-resize-handle:hover,
      .voxium-resize-handle:active {
        background: var(--accent-color, #007bff);
        opacity: 0.6;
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
      
      .voxium-resize-handle.bottom {
        bottom: 0;
        left: 0;
      }
      
      /* Mobile responsive adjustments */
      @media (max-width: 768px) {
        .voxium-container {
          flex-direction: column;
        }
        
        .voxium-panel.overlay {
          position: absolute;
          z-index: 100;
          box-shadow: 0 4px 20px rgba(0, 0, 0, 0.3);
          border-radius: 8px;
          margin: 8px;
        }
        
        .voxium-panel-header {
          padding: 12px;
        }
        
        .voxium-resize-handle {
          width: 12px;
          height: 12px;
        }
      }
      
      /* Accessibility enhancements */
      .voxium-panel:focus-within {
        outline: 2px solid var(--focus-color, #4A90E2);
        outline-offset: 2px;
      }
      
      /* High contrast mode */
      @media (prefers-contrast: high) {
        .voxium-panel {
          border-width: 2px;
          border-color: #000;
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
      
      /* Dark theme */
      .voxium-container.dark {
        --voxium-bg: #1a1a1a;
        --panel-bg: #2a2a2a;
        --header-bg: #333;
        --border-color: #444;
        --text-color: #e0e0e0;
        --focus-color: #66b3ff;
      }
    `;
    document.head.appendChild(style);
  }

  // Panel Management
  private setupPanels(): void {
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

  private createContainer(): HTMLElement {
    const container = document.createElement('div');
    container.className = 'voxium-container';
    document.body.appendChild(container);
    return container;
  }

  private createPanel(name: string, config: PanelConfig): HTMLElement {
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
      panel.style.flexGrow = config.flexGrow.toString();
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

  private createPanelHeader(name: string, config: PanelConfig): HTMLElement {
    const header = document.createElement('div');
    header.className = 'voxium-panel-header';
    
    const title = document.createElement('h3');
    title.className = 'voxium-panel-title';
    title.textContent = name.charAt(0).toUpperCase() + name.slice(1);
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

  private createControlButton(type: string, icon: string, label: string): HTMLButtonElement {
    const button = document.createElement('button');
    button.className = `voxium-panel-button voxium-${type}`;
    button.innerHTML = icon;
    button.setAttribute('aria-label', label);
    button.setAttribute('title', label);
    return button;
  }

  // Resize Functionality
  private addResizeHandles(panel: HTMLElement, name: string): void {
    const config = this.panels[name];
    const handles: Array<{ element: HTMLElement; direction: string; side: string }> = [];
    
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

  private setupResize(handle: HTMLElement, panel: HTMLElement, direction: string, panelName: string): void {
    let isResizing = false;
    let startPos = 0;
    let startSize = 0;
    
    const startResize = (e: MouseEvent | Touch) => {
      isResizing = true;
      startPos = direction === 'horizontal' ? e.clientX : e.clientY;
      startSize = direction === 'horizontal' ? panel.offsetWidth : panel.offsetHeight;
      document.body.style.cursor = direction === 'horizontal' ? 'ew-resize' : 'ns-resize';
      document.body.style.userSelect = 'none';
    };
    
    const doResize = (e: MouseEvent | Touch) => {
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
    
    handle.addEventListener('mousedown', (e) => {
      e.preventDefault();
      startResize(e);
    });
    
    handle.addEventListener('touchstart', (e) => {
      e.preventDefault();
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
  public togglePanel(name: string): void {
    const panel = this.uiState.panels[name];
    if (!panel) return;
    
    panel.collapsed = !panel.collapsed;
    panel.element.classList.toggle('collapsed', panel.collapsed);
    
    // Update collapse button
    const collapseBtn = panel.element.querySelector('.voxium-collapse') as HTMLButtonElement;
    if (collapseBtn) {
      collapseBtn.innerHTML = panel.collapsed ? '▶' : '◀';
      collapseBtn.setAttribute('aria-label', 
        panel.collapsed ? 'Expand panel' : 'Collapse panel'
      );
    }
    
    // Announce state change for screen readers
    this.announceStateChange(`${name} panel ${panel.collapsed ? 'collapsed' : 'expanded'}`);
    
    this.savePreferences();
    this.dispatchEvent(new CustomEvent('voxium:panelCollapsed', { detail: { panel: name, collapsed: panel.collapsed } }));
  }

  public hidePanel(name: string): void {
    const panel = this.uiState.panels[name];
    if (!panel) return;
    
    panel.visible = false;
    panel.element.style.display = 'none';
    
    // Announce state change
    this.announceStateChange(`${name} panel hidden`);
    
    this.savePreferences();
    this.dispatchEvent(new CustomEvent('voxium:panelHidden', { detail: { panel: name } }));
  }

  public showPanel(name: string): void {
    const panel = this.uiState.panels[name];
    if (!panel) return;
    
    panel.visible = true;
    panel.element.style.display = '';
    
    // Announce state change
    this.announceStateChange(`${name} panel shown`);
    
    this.savePreferences();
    this.dispatchEvent(new CustomEvent('voxium:panelShown', { detail: { panel: name, element: panel.element } }));
  }

  public getPanelState(name: string): PanelState | null {
    return this.uiState.panels[name] || null;
  }

  // Layout Management
  public setLayout(layout: UIState['layout']): void {
    this.uiState.layout = layout;
    this.applyOptimalLayout();
    this.savePreferences();
  }

  private applyOptimalLayout(): void {
    const layout = this.uiState.layout === 'auto' ? this.detectOptimalLayout() : { layout: this.uiState.layout };
    
    const container = document.querySelector('.voxium-container');
    if (container) {
      container.className = `voxium-container layout-${layout.layout}`;
    }
    
    this.dispatchEvent(new CustomEvent('voxium:layoutChange', { 
      detail: { layout: layout.layout } 
    }));
  }

  // Event Management
  private setupEventListeners(): void {
    // Window resize
    let resizeTimeout: number;
    window.addEventListener('resize', () => {
      clearTimeout(resizeTimeout);
      resizeTimeout = window.setTimeout(() => {
        this.deviceInfo = this.detectDevice();
        this.screenInfo = this.detectScreen();
        this.applyOptimalLayout();
        this.dispatchEvent(new CustomEvent('voxium:windowResize'));
      }, 250);
    });

    // Orientation change
    window.addEventListener('orientationchange', () => {
      setTimeout(() => {
        this.deviceInfo = this.detectDevice();
        this.screenInfo = this.detectScreen();
        this.applyOptimalLayout();
        this.dispatchEvent(new CustomEvent('voxium:orientationChange', {
          detail: { orientation: this.deviceInfo.orientation }
        }));
      }, 100);
    });
  }

  private setupResizeObserver(): void {
    if ('ResizeObserver' in window) {
      Object.keys(this.panels).forEach(name => {
        const panel = this.uiState.panels[name];
        if (panel) {
          const observer = new ResizeObserver(entries => {
            entries.forEach(entry => {
              this.emitResizeEvent(name, 'both', {
                width: entry.contentRect.width,
                height: entry.contentRect.height
              });
            });
          });
          observer.observe(panel.element);
          this.resizeObservers.set(name, observer);
        }
      });
    }
  }

  private emitResizeEvent(panelName: string, direction: string, size: number | { width: number; height: number }): void {
    this.dispatchEvent(new CustomEvent('voxium:panelResize', {
      detail: { panel: panelName, direction, size }
    }));
  }

  // Accessibility
  private announceStateChange(message: string): void {
    const announcement = document.createElement('div');
    announcement.setAttribute('aria-live', 'polite');
    announcement.setAttribute('aria-atomic', 'true');
    announcement.style.position = 'absolute';
    announcement.style.left = '-10000px';
    announcement.style.width = '1px';
    announcement.style.height = '1px';
    announcement.style.overflow = 'hidden';
    announcement.textContent = message;
    
    document.body.appendChild(announcement);
    setTimeout(() => document.body.removeChild(announcement), 1000);
  }

  // Preferences Management
  private savePreferences(): void {
    try {
      const preferences = {
        layout: this.uiState.layout,
        theme: this.uiState.theme,
        panels: Object.fromEntries(
          Object.entries(this.uiState.panels).map(([name, panel]) => [
            name,
            {
              visible: panel.visible,
              collapsed: panel.collapsed,
              width: panel.element.style.width,
              height: panel.element.style.height
            }
          ])
        )
      };
      localStorage.setItem('voxium-ui-preferences', JSON.stringify(preferences));
    } catch (error) {
      console.warn('Could not save UI preferences:', error);
    }
  }

  private loadUserPreferences(): void {
    try {
      const saved = localStorage.getItem('voxium-ui-preferences');
      if (saved) {
        const preferences = JSON.parse(saved);
        
        // Apply saved layout
        if (preferences.layout) {
          this.uiState.layout = preferences.layout;
        }
        
        // Apply saved panel states
        if (preferences.panels) {
          Object.entries(preferences.panels).forEach(([name, state]: [string, any]) => {
            const panel = this.uiState.panels[name];
            if (panel && state) {
              if (state.width) panel.element.style.width = state.width;
              if (state.height) panel.element.style.height = state.height;
              
              if (state.visible === false) this.hidePanel(name);
              if (state.collapsed === true) this.togglePanel(name);
            }
          });
        }
      }
    } catch (error) {
      console.warn('Could not load UI preferences:', error);
    }
  }

  // Public API
  public getDeviceInfo(): DeviceInfo {
    return { ...this.deviceInfo };
  }

  public getScreenInfo(): ScreenInfo {
    return { ...this.screenInfo };
  }

  public reset(): void {
    localStorage.removeItem('voxium-ui-preferences');
    location.reload();
  }
}