//
//  GameViewController.swift
//  SprityBirdInSwift
//
//  Created by Frederick Siu on 6/6/14.
//  Copyright (c) 2014 Frederick Siu. All rights reserved.
//

import UIKit
import SpriteKit
import QuartzCore
import GameKit

class GameViewController: UIViewController, SceneDelegate {
    func rankingsView() -> UIButton {
        return self.RankingsButton
    }
    
    @IBOutlet
    var gameView: SKView!
    @IBOutlet
    var getReadyView: UIView!
    @IBOutlet
    var gameOverView: UIView!
    @IBOutlet
    var medalImageView: UIImageView!
    @IBOutlet
    var currentScore: UILabel!
    @IBOutlet
    var bestScoreLabel: UILabel!
    
    @IBOutlet var RankingsButton: UIButton!
    
    
    var scene: Scene?
    var flash: UIView?
    var musicPlayer:MusicPlayer?
	
    override init(nibName nibNameOrNil: String!, bundle nibBundleOrNil: Bundle!) {
		scene = Scene(size: gameView.bounds.size)
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
	}
    
    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
    }

    convenience init() {
        self.init(nibName: nil, bundle: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidLoad()  {
        super.viewDidLoad()
        GameCenter().authenticateLocalPlayer()
        // Create and configure the scene.
        let size = gameView.bounds.size
        self.scene = Scene(size: size)
        self.scene!.scaleMode = .aspectFill
        self.scene!.sceneDelegate = self

        // Present the scene
        self.gameOverView.alpha = 0
        self.gameOverView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)

        self.gameView.presentScene(scene)
        do {
            self.musicPlayer = try MusicPlayer(filename: "TechyOwlFlyerMusic", type: "mp3")
            self.musicPlayer?.play()
        }catch {}

        // Observe app background/foreground notifications to pause/resume music
        NotificationCenter.default.addObserver(self, selector: #selector(appDidEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appWillEnterForeground), name: UIApplication.willEnterForegroundNotification, object: nil)
    }
    
    override func viewDidDisappear(_ animated: Bool) {
        self.musicPlayer?.stop();
    }
    
    override func viewWillAppear(_ animated: Bool) {
        self.musicPlayer?.play();
    }

    @objc func appDidEnterBackground() {
        self.musicPlayer?.stop()
    }

    @objc func appWillEnterForeground() {
        self.musicPlayer?.play()
    }

    @available(iOS, deprecated: 26.0, message: "Using legacy Game Center UI")
    @IBAction func openLeaderboard(_ sender: Any) {
        #if DEBUG
        print("ran")
        #endif
        GameCenter().showLeaderboard(delegate: self)
    }

    @available(iOS, deprecated: 26.0, message: "Using legacy Game Center UI")
    func openLeaderBoard(sender:UIButton) {
        #if DEBUG
        print("ran")
        #endif
        GameCenter().showLeaderboard(delegate: self)
    }

    @available(iOS, deprecated: 26.0, message: "Using legacy Game Center UI")
    @objc func handleTap(gestureRecognizer: UIGestureRecognizer) {
        var point = gestureRecognizer.location(in: self.view)
        point = self.RankingsButton.convert(point, from:self.view)
        if self.RankingsButton.bounds.contains(point){
            GameCenter().showLeaderboard(delegate: self)
        }
        self.scene?.isUserInteractionEnabled = true;
        self.gameView.removeGestureRecognizer(gestureRecognizer)
        self.scene?.startGame()
    }
    
    func eventStart() {
        UIView.animate(withDuration: 0.2, animations: {
        self.gameOverView.alpha = 0
        self.gameOverView.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        self.flash!.alpha = 0
        self.getReadyView.alpha = 1
            }, completion: {
                (Bool) -> Void in self.flash!.removeFromSuperview()
            });
    }
    
    func eventPlay() {
        UIView.animate(withDuration: 0.5, animations: {
            self.getReadyView.alpha = 0
		});
    }
    
    @available(iOS, deprecated: 26.0, message: "Using legacy Game Center UI")
    func eventBirdDeath() {
        self.flash = UIView(frame: self.view.frame)
        self.flash!.backgroundColor = UIColor.white
        self.flash!.alpha = 0.9

        // Set medal BEFORE animation starts to prevent flashing
        // Award medal based on static score brackets (not tied to best score)
        if(self.scene!.score >= 50){
            self.medalImageView.image = UIImage(named: "medal_platinum")
        }else if (self.scene!.score >= 30){
            self.medalImageView.image = UIImage(named: "medal_gold")
        }else if (self.scene!.score >= 15){
            self.medalImageView.image = UIImage(named: "medal_silver")
        }else if (self.scene!.score >= 5){
            self.medalImageView.image = UIImage(named: "medal_bronze")
        }else{
            self.medalImageView.image = nil
        }

        // Set scores BEFORE animation starts
        self.currentScore.text = NSString(format: "%li", self.scene!.score) as String
        self.bestScoreLabel.text = String(Score.bestScoreCache())

        // shakeFrame

        UIView.animate(withDuration: 0.6, delay: 0.0, options: UIView.AnimationOptions.curveEaseIn, animations: {
            // Display game over
            self.flash!.alpha = 0.4
            self.gameOverView.alpha = 1
            self.gameOverView.transform = CGAffineTransform(scaleX: 1, y: 1)
            },
            completion: {(Bool) -> Void in
                self.flash!.isUserInteractionEnabled = false
                self.scene?.isUserInteractionEnabled = false;
                let tapGesture = UITapGestureRecognizer.init(target: self, action: #selector(self.handleTap));
                tapGesture.cancelsTouchesInView = false
                self.gameView.addGestureRecognizer(tapGesture)
            })

    }

    func eventGameOver(score: Int) {
        // Register score with GameCenter
        Score.registerScore(score, onNewBest: nil)
    }

    func shakeFrame() {
        let animation = CABasicAnimation(keyPath: "position")
        animation.duration = 0.05
        animation.repeatCount = 4
        animation.autoreverses = true
        let fromPoint = CGPoint(x: self.view.center.x - 4.0, y: self.view.center.y)
        let toPoint = CGPoint(x: self.view.center.x + 4.0, y: self.view.center.y)
        
        let fromValue = NSValue(cgPoint: fromPoint)
        let toValue = NSValue(cgPoint: toPoint)
        animation.fromValue = fromValue
        animation.toValue = toValue
        self.view.layer.add(animation, forKey: "position")
    }
}

// MARK: - GKGameCenterControllerDelegate
@available(iOS, deprecated: 26.0, message: "Using legacy Game Center delegate")
extension GameViewController: GKGameCenterControllerDelegate {
    func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        gameCenterViewController.dismiss(animated: true, completion: nil)
    }
}
